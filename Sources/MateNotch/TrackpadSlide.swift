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
    private var recognizer = SlideRecognizer()
    private var level: Float = 0                     // hareketin güncel hedefi; aygıttan geri okumak Bluetooth'ta kayma yapar
    private var levelReady = false
    private var volumeDevice = AudioObjectID()
    private var wakeObserver: NSObjectProtocol?

    // Hareket sürerken sayfa da kaymasın diye kaydırma olayları yutulur
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var dropMomentumUntil = Date.distantPast

    // MARK: Aç / kapat

    func apply() {
        stop()
        guard UserDefaults.standard.bool(forKey: Pref.trackpadSlide) else { return }
        recognizer = SlideRecognizer()
        switch UserDefaults.standard.string(forKey: Pref.trackpadEdge) ?? "normal" {
        case "narrow": recognizer.edge = 0.24
        case "wide": recognizer.edge = 0.38
        default: recognizer.edge = 0.3
        }
        startDevices()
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
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let s = tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil; tapSource = nil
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
        DispatchQueue.main.async { TrackpadSlide.shared.handle(points) }
        return 0
    }

    private func handle(_ points: [CGPoint]) {
        guard !running.isEmpty else { return }
        let before = recognizer.phase
        let steps = recognizer.frame(points)
        let now = recognizer.phase
        if now != before {
            switch now {
            case .candidate: levelReady = false; setTap(true)
            case .active(let side): levelReady = begin(side)
            case .idle, .rejected:
                if case .active = before { dropMomentumUntil = Date().addingTimeInterval(1.5) }     // parmak kalkınca süren kayma
                else if case .candidate = before { setTap(false) }
            }
        }
        if steps != 0, levelReady, case .active(let side) = now { change(side, by: steps) }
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
            HUDService.shared.show(.volume, level: Double(next), muted: next == 0)
        case .left:
            guard HUDService.setBrightness(next) else { return }
            level = next
            HUDService.shared.show(.brightness, level: Double(next))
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

    private func setTap(_ on: Bool) {
        if tap == nil, on, AXIsProcessTrusted() {
            tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue), callback: { _, type, event, _ in
                TrackpadSlide.shared.swallow(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: nil)
            if let t = tap {
                tapSource = CFMachPortCreateRunLoopSource(nil, t, 0)
                CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
            }
        }
        if on { dropMomentumUntil = .distantPast }
        if let t = tap { CGEvent.tapEnable(tap: t, enable: on) }
    }

    private func swallow(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type == .scrollWheel else { return false }
        switch recognizer.phase {
        case .candidate, .active: return true
        case .idle, .rejected:
            if Date() < dropMomentumUntil {
                // Hareketin devamı: son "bitti" olayı ve ivmeyle süren kayma
                if event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0 { return true }
                if event.getIntegerValueField(.scrollWheelEventScrollPhase) == 4 { return true }       // ended
            }
            if let t = tap { CGEvent.tapEnable(tap: t, enable: false) }        // iş bitti: normal kaydırmaya hiç dokunma
            return false
        }
    }
}
