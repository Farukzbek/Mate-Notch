import AppKit
import CoreAudio

// MARK: - Trackpad kenarı: iki parmakla sağ kenarda ses, sol kenarda parlaklık (%1'lik adımlar)

/// Parmak konumlarını macOS'un özel MultitouchSupport çerçevesinden okur (kaydırma olaylarında konum bilgisi yok).
/// Yalnızca yerleşik trackpad dinlenir ve yalnızca ayar açıkken çalışır.
final class TrackpadSlide {
    static let shared = TrackpadSlide()

    private typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
    private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias IsBuiltIn = @convention(c) (UnsafeMutableRawPointer) -> Bool

    private static let handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY)
    private static func fn<T>(_ name: String, _ type: T.Type) -> T? { handle.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) } }

    private var devices: CFArray?                    // aygıtlar yaşadığı sürece tutulmalı
    private var running: [UnsafeMutableRawPointer] = []
    private var wakeObserver: NSObjectProtocol?

    // Parmak kareleri ve kaydırma olayları kendi iş parçacıklarında işlenir: arayüz meşgulken bile sayfa kaymaz.
    // Aşağıdakiler `lock` altında okunup yazılır.
    private let lock = NSLock()
    private var listening = false
    private var recognizer = SlideRecognizer()
    private var swallowing = false                   // etkin hareketin kaydırma akışı (ivmesi dahil) yutuluyor
    private var gesture = 0                          // her yeni harekette artar
    private var pending = 0                          // henüz uygulanmamış %1'lik adımlar
    private var flushing = false

    // Yalnızca ana iş parçacığında
    private var applied = 0                          // seviyesi okunmuş hareket
    private var level: Float = 0                     // hareketin güncel hedefi; aygıttan geri okumak Bluetooth'ta kayma yapar
    private var levelReady = false
    private var volumeDevice = AudioObjectID()
    private var tap: CFMachPort?
    private var tapLoop: CFRunLoop?

    // MARK: Aç / kapat

    func apply() {
        stop()
        guard UserDefaults.standard.bool(forKey: Pref.trackpadSlide) else { return }
        var r = SlideRecognizer()
        switch UserDefaults.standard.string(forKey: Pref.trackpadEdge) ?? "normal" {
        case "narrow": r.edge = 0.24
        case "wide": r.edge = 0.38
        default: r.edge = 0.3
        }
        lock.withLock { recognizer = r; swallowing = false; pending = 0; listening = true }
        startDevices()
        startTap()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.apply() }     // uykudan sonra akış kesilebiliyor
        }
    }

    private func startDevices() {
        guard let create = Self.fn("MTDeviceCreateList", CreateList.self), let register = Self.fn("MTRegisterContactFrameCallback", Register.self),
              let start = Self.fn("MTDeviceStart", Start.self), let builtIn = Self.fn("MTDeviceIsBuiltIn", IsBuiltIn.self),
              let list = create()?.takeRetainedValue() else { return }
        devices = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let d = UnsafeMutableRawPointer(mutating: raw)
            guard builtIn(d) else { continue }
            register(d, Self.callback)
            _ = start(d, 0)
            running.append(d)
        }
    }

    private func stop() {
        if let o = wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(o); wakeObserver = nil }
        let unregister = Self.fn("MTUnregisterContactFrameCallback", Register.self), halt = Self.fn("MTDeviceStop", Stop.self)
        for d in running { unregister?(d, Self.callback); _ = halt?(d) }
        running = []; devices = nil
        lock.withLock { listening = false; swallowing = false; pending = 0 }
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let l = tapLoop { CFRunLoopStop(l) }
        tap = nil; tapLoop = nil
    }

    // MARK: Dokunuşlar

    /// Çerçevenin dokunuş kaydı 96 bayt: durum 20. baytta, 0…1 arası konum 32. ve 36. baytta.
    private static let callback: Callback = { _, touches, count, _, _ in
        var points: [CGPoint] = []
        if let touches {
            for i in 0..<Int(count) {
                let t = touches + i * 96
                let state = t.load(fromByteOffset: 20, as: Int32.self)
                guard state == 3 || state == 4 else { continue }              // yalnızca yüzeye basan parmaklar
                points.append(CGPoint(x: CGFloat(t.load(fromByteOffset: 32, as: Float.self)), y: CGFloat(t.load(fromByteOffset: 36, as: Float.self))))
            }
        }
        TrackpadSlide.shared.handle(points)
        return 0
    }

    /// Çerçevenin kendi iş parçacığında çalışır.
    private func handle(_ points: [CGPoint]) {
        lock.lock(); defer { lock.unlock() }
        guard listening else { return }
        let before = recognizer.phase
        let steps = recognizer.frame(points)
        let now = recognizer.phase
        guard case .active(let side) = now else { return }
        if now != before { gesture += 1; pending = 0; swallowing = true }
        pending += steps
        guard !flushing, pending != 0 else { return }
        flushing = true
        DispatchQueue.main.async { self.flush(side) }
    }

    /// Biriken adımları ekran hızında (en çok ~60/sn) topluca uygular; trackpad saniyede 100'den fazla kare gönderiyor.
    private func flush(_ side: SlideRecognizer.Side) {
        let (steps, id): (Int, Int) = lock.withLock {
            let n = pending
            pending = 0
            if n == 0 { flushing = false }
            return (n, gesture)
        }
        guard steps != 0 else { return }
        if id != applied { applied = id; levelReady = begin(side); if tap == nil { startTap() } }     // izin sonradan verilmiş olabilir
        if levelReady { change(side, by: steps) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) {
            let s: SlideRecognizer.Side = self.lock.withLock { if case .active(let now) = self.recognizer.phase { return now }; return side }
            self.flush(s)
        }
    }

    private func begin(_ side: SlideRecognizer.Side) -> Bool {
        switch side {
        case .right:
            volumeDevice = HUDService.defaultOutput()
            guard let v = HUDService.readVolume(volumeDevice) else { return false }
            level = v
        case .left:
            guard let b = HUDService.readBrightness() else { return false }
            level = b
        }
        level = (level * 100).rounded() / 100
        return true
    }

    private func change(_ side: SlideRecognizer.Side, by steps: Int) {
        let next = min(1, max(0, ((level * 100).rounded() + Float(steps)) / 100))
        switch side {
        case .right:
            level = next
            setVolume(next)
            HUDService.shared.show(.volume, level: Double(next), muted: next == 0, own: true)
        case .left:
            guard HUDService.setBrightness(next) else { return }
            level = next
            HUDService.shared.show(.brightness, level: Double(next), own: true)
        }
    }

    private func setVolume(_ v: Float) {
        var a = AudioObjectPropertyAddress(mSelector: 0x766D7663, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)   // 'vmvc'
        var f = Float32(v)
        AudioObjectSetPropertyData(volumeDevice, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &f)
        // Sıfırda aygıtı sessize de al (yalnızca düzeyi 0 yapmak hafif ses sızdırıyor)
        a.mSelector = kAudioDevicePropertyMute
        var mute: UInt32 = v == 0 ? 1 : 0
        AudioObjectSetPropertyData(volumeDevice, &a, 0, nil, 4, &mute)
    }

    // MARK: Kaydırmayı yutma (Erişilebilirlik izni varsa)

    private func startTap() {
        guard tap == nil, AXIsProcessTrusted(),
              let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue), callback: { _, type, event, _ in
                  TrackpadSlide.shared.swallow(type, event) ? nil : Unmanaged.passUnretained(event)
              }, userInfo: nil) else { return }
        tap = t
        let source = CFMachPortCreateRunLoopSource(nil, t, 0)
        let ready = DispatchSemaphore(value: 0)
        var loop: CFRunLoop?
        let thread = Thread {
            loop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(loop, source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.name = "TrackpadSlide"
        thread.start()
        ready.wait()
        tapLoop = loop
        CGEvent.tapEnable(tap: t, enable: true)
    }

    /// Kaydırma olayı yutulsun mu? Kendi iş parçacığında çalışır.
    private func swallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            DispatchQueue.main.async { if let t = self.tap { CGEvent.tapEnable(tap: t, enable: true) } }
            return false
        }
        guard type == .scrollWheel else { return false }
        let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase), momentum = event.getIntegerValueField(.scrollWheelEventMomentumPhase)
        guard phase != 0 || momentum != 0 else { return false }                 // fare tekerleği
        lock.lock(); defer { lock.unlock() }
        switch recognizer.phase {
        case .candidate, .active: return true
        case .idle, .rejected:
            if phase == 1 || phase == 128 { swallowing = false }                // began / mayBegin: yeni, bizi ilgilendirmeyen kaydırma
            return swallowing                                                   // hareketin kalanı ve ivmesi
        }
    }
}
