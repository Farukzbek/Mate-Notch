import AppKit
import CoreAudio
import SwiftUI

// MARK: - Küçük açılır menü yardımcısı (notch açıkken kapanmasın diye menü boyunca kilitlenir)

final class ClosureMenuItem: NSMenuItem {
    private let block: () -> Void
    init(_ title: String, checked: Bool = false, _ block: @escaping () -> Void) {
        self.block = block
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { block() }
}

enum PopMenu {
    static func show(_ items: [NSMenuItem]) {
        let menu = NSMenu()
        items.forEach { menu.addItem($0) }
        NotchState.shared.inputFocused = true
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        NotchState.shared.inputFocused = false
    }
}

// MARK: - Ses çıkışı seçici

enum AudioOutputs {
    struct Device { let id: AudioObjectID; let name: String }

    static func list() -> [Device] {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size) == 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids) == 0 else { return [] }
        return ids.compactMap { id in
            var oa = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var s: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &oa, 0, nil, &s) == 0, s > 0 else { return nil }
            let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(s), alignment: MemoryLayout<AudioBufferList>.alignment)
            defer { raw.deallocate() }
            guard AudioObjectGetPropertyData(id, &oa, 0, nil, &s, raw) == 0 else { return nil }
            let bufs = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
            guard bufs.reduce(0, { $0 + Int($1.mNumberChannels) }) > 0 else { return nil }
            var nameRef: Unmanaged<CFString>?
            var ns = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var na = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &na, 0, nil, &ns, &nameRef) == 0, let n = nameRef?.takeRetainedValue() else { return nil }
            return Device(id: id, name: n as String)
        }
    }

    static func setDefault(_ id: AudioObjectID) {
        var dev = id
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &dev)
    }

    static func showMenu() {
        let cur = HUDService.defaultOutput()
        PopMenu.show(list().map { d in ClosureMenuItem(d.name, checked: d.id == cur) { setDefault(d.id) } })
    }
}

struct LikeButton: View {
    @ObservedObject var media = MediaService.shared
    var body: some View {
        if let liked = media.liked {
            Button { media.toggleLike() } label: {
                Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: 13))
                    .foregroundStyle(liked ? Color(red: 1, green: 0.35, blue: 0.5) : .white)
            }
            .buttonStyle(PressStyle()).tip(liked ? L("Beğenmekten vazgeç") : L("Şarkıyı beğen"), .top)
        }
    }
}

struct SleepTimerButton: View {
    @ObservedObject var media = MediaService.shared
    var body: some View {
        Button { show() } label: {
            Image(systemName: media.sleepEnd == nil ? "moon.zzz" : "moon.zzz.fill").font(.system(size: 13))
                .foregroundStyle(media.sleepEnd == nil ? Color.white : Color(red: 0.6, green: 0.7, blue: 1))
        }
        .buttonStyle(PressStyle()).tip(media.sleepEnd == nil ? L("Uyku zamanlayıcısı") : L("Müzik kapanacak"), .top)
    }

    private func show() {
        var items: [ClosureMenuItem] = []
        if let end = media.sleepEnd {
            let m = max(1, Int(end.timeIntervalSinceNow / 60.0 + 0.5))
            items.append(ClosureMenuItem(L("İptal et (kalan \(m) dk)")) { media.setSleep(minutes: nil) })
        }
        for m in [15, 30, 45, 60, 90] { items.append(ClosureMenuItem(L("\(m) dk sonra durdur")) { media.setSleep(minutes: m) }) }
        items.append(ClosureMenuItem(L("Bu şarkı bitince durdur")) { media.setSleep(minutes: nil, untilTrackEnds: true) })
        PopMenu.show(items)
    }
}

struct OutputPickerButton: View {
    var body: some View {
        Button { AudioOutputs.showMenu() } label: { Image(systemName: "airplayaudio").font(.system(size: 13)) }
            .buttonStyle(PressStyle()).tip(L("Ses çıkışı"), .top)
    }
}

// MARK: - Apple Kısayolları

enum ShortcutsService {
    static var available: Bool { FileManager.default.isExecutableFile(atPath: "/usr/bin/shortcuts") }

    static func list(_ done: @escaping ([String]) -> Void) {
        DispatchQueue.global().async {
            let p = Process(); let pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["list"]
            p.standardOutput = pipe; p.standardError = Pipe()
            try? p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let names = (String(data: data, encoding: .utf8) ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            DispatchQueue.main.async { done(names) }
        }
    }

    static func run(_ name: String) {
        execute(name) { ok, error in
            if ok { BannerService.shared.post(NotchBanner(icon: "bolt.fill", title: name, subtitle: L("Kısayol çalıştı"), tint: .yellow)) }
            else { reportFailure(name, error) }
        }
    }

    static func reportFailure(_ name: String, _ error: String) {
        BannerService.shared.post(NotchBanner(icon: "exclamationmark.triangle.fill", title: name,
                                              subtitle: error.isEmpty ? L("Kısayol çalışmadı") : error, tint: .orange))
    }

    /// Kısayolu çalıştırır. Ad yerine kimlik (UUID) verilir: `Process`, argümanlardaki ü, ş, ç gibi harfleri
    /// ayrık biçime (u + ¨) çevirdiği için `shortcuts` adı bulamayıp "Kestirme bulunamadı" diyordu.
    static func execute(_ name: String, done: @escaping (_ ok: Bool, _ error: String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let id = identifier(for: name) else {
                DispatchQueue.main.async { done(false, L("Kısayol bulunamadı")) }
                return
            }
            let p = Process(); let err = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["run", id]
            p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = err
            do { try p.run() } catch {
                DispatchQueue.main.async { done(false, error.localizedDescription) }
                return
            }
            let data = err.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let message = (String(data: data, encoding: .utf8) ?? "")
                .replacingOccurrences(of: "Error: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let ok = p.terminationStatus == 0
            DispatchQueue.main.async { done(ok, message) }
        }
    }

    private static func identifier(for name: String) -> String? {
        let p = Process(); let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["list", "--show-identifiers"]
        p.standardInput = FileHandle.nullDevice; p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return parseIdentifier(String(data: data, encoding: .utf8) ?? "", name: name)
    }

    /// Satır biçimi: "Ad (UUID)". Swift'in metin karşılaştırması birleşik/ayrık yazımı eşit sayar.
    static func parseIdentifier(_ list: String, name: String) -> String? {
        for line in list.split(separator: "\n") where line.hasSuffix(")") {
            guard let open = line.range(of: " (", options: .backwards), String(line[..<open.lowerBound]) == name else { continue }
            return String(line[open.upperBound..<line.index(before: line.endIndex)])
        }
        return nil
    }

    static func showMenu() {
        list { names in
            if names.isEmpty {
                PopMenu.show([ClosureMenuItem(L("Kısayol bulunamadı")) {}])
            } else {
                PopMenu.show(names.map { n in ClosureMenuItem(n) { run(n) } })
            }
        }
    }
}
