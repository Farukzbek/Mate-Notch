import SwiftUI
import CoreAudio

// MARK: - Apple dışı kulaklıklar için simge seçimi (aygıt adına göre saklanır)

extension BluetoothService {
    static let iconChoicesKey = "headphoneIcons"

    static func isAppleAudio(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("airpods") || n.contains("beats") || n.contains("earpods")
    }

    /// Kullanıcının seçtiği simge adı ("speaker": hoparlör sayılsın); seçim yoksa nil.
    static func customIcon(_ name: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: iconChoicesKey) as? [String: String])?[name]
    }

    static func setCustomIcon(_ icon: String?, for name: String) {
        var all = (UserDefaults.standard.dictionary(forKey: iconChoicesKey) as? [String: String]) ?? [:]
        all[name] = icon
        UserDefaults.standard.set(all, forKey: iconChoicesKey)
    }

    /// Şu anki ses çıkışı, simgesi seçilebilen bir aygıtsa adı: Apple dışı Bluetooth, USB ya da kablolu kulaklık.
    static func selectableDevice() -> String? {
        let dev = HUDService.defaultOutput()
        guard let (name, isBT) = nameAndTransport(dev), !isAppleAudio(name) else { return nil }
        var t = UInt32(0); var size = UInt32(4)
        var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(dev, &a, 0, nil, &size, &t)
        return isBT || t == kAudioDeviceTransportTypeUSB || customIcon(name) != nil || headphoneIcon(dev) != nil ? name : nil
    }
}

struct HeadphoneIconRow: View {
    @State private var device = BluetoothService.selectableDevice()
    @State private var choice = BluetoothService.selectableDevice().flatMap { BluetoothService.customIcon($0) }
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()
    private let icons = ["headphones", "earbuds", "earpods", "airpods", "airpodspro", "airpodsmax", "beats.headphones", "speaker"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kulaklık simgesi")
                Spacer()
                if let device { Text(device).foregroundStyle(.secondary).lineLimit(1) }
            }
            if let device {
                HStack(spacing: 6) {
                    button(nil, device) { Text("Otomatik").font(.system(size: 11, weight: .medium)).padding(.horizontal, 8) }
                    ForEach(icons, id: \.self) { id in
                        button(id, device) {
                            Image(systemName: id == "speaker" ? "hifispeaker.fill" : id).font(.system(size: 14)).frame(width: 32)
                        }
                        .help(id == "speaker" ? L("Hoparlör") : "")
                    }
                }
            } else {
                Text("Apple dışı bir kulaklık bağlıyken ses göstergesindeki simgesini buradan seçebilirsin.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onReceive(tick) { _ in
            let d = BluetoothService.selectableDevice()
            if d != device { device = d; choice = d.flatMap { BluetoothService.customIcon($0) } }
        }
    }

    private func button<V: View>(_ id: String?, _ device: String, @ViewBuilder label: () -> V) -> some View {
        Button {
            BluetoothService.setCustomIcon(id, for: device)
            choice = id
            NotchController.shared.showCollapsedResult()
            HUDService.shared.preview(.volume)
        } label: {
            label()
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(choice == id ? Color.accentColor : Color.primary.opacity(0.08)))
                .foregroundStyle(choice == id ? Color.white : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
