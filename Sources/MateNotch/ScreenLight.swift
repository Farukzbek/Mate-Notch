import AppKit
import SwiftUI

// MARK: - Ayna ışığı: ekranın tüm çerçevesi yumuşak bir ışık paneline dönüşür.
// Işık açıkken yerleşik ekranın parlaklığı sona kaldırılır; ışık kapanınca eski değerine döner.

final class ScreenLight {
    static let shared = ScreenLight()
    private var panel: NSPanel?
    private var savedBrightness: Float?
    private var on = false

    func set(_ value: Bool) { value ? show() : hide() }

    private func show() {
        guard !on else { return }
        on = true
        let frame = NotchState.shared.geometry.screenFrame
        if panel == nil {
            let p = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true
            p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)     // notch panelinin hemen altında
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: ScreenLightView())
            host.sizingOptions = []
            p.contentView = host
            p.alphaValue = 0
            panel = p
        }
        panel?.setFrame(frame, display: true)
        panel?.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.3; panel?.animator().alphaValue = 1 }
        if savedBrightness == nil, let b = HUDService.readBrightness() {
            HUDService.shared.muteBrightness()
            if HUDService.setBrightness(1) { savedBrightness = b }
        }
    }

    func hide() {
        guard on else { return }
        on = false
        restoreBrightness()
        guard let p = panel else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; p.animator().alphaValue = 0 }) { [weak self] in
            if self?.on == false { p.orderOut(nil) }
        }
    }

    private func restoreBrightness() {
        guard let old = savedBrightness else { return }
        savedBrightness = nil
        // Kullanıcı ışık açıkken parlaklığı kendisi belirgin biçimde değiştirdiyse onun seçimine dokunma
        if let now = HUDService.readBrightness(), now < 0.85 { return }
        HUDService.shared.muteBrightness()
        _ = HUDService.setBrightness(old)
    }
}

struct ScreenLightView: View {
    @AppStorage("mirrorLightLevel") var level = 1.0         // 0,2…1
    @AppStorage("mirrorLightSize") var size = 120.0         // 40…240 pt: çerçevenin kalınlığı
    @AppStorage("mirrorLightColor") var color = "white"

    static func tint(_ id: String) -> Color {
        switch id {
        case "yellow": return Color(red: 1.0, green: 0.82, blue: 0.40)     // sıcak ışık
        case "blue": return Color(red: 0.55, green: 0.76, blue: 1.0)       // soğuk ışık
        default: return .white
        }
    }

    var body: some View {
        ZStack {
            Rectangle().fill(Self.tint(color))
            RoundedRectangle(cornerRadius: 70, style: .continuous)
                .padding(size)
                .blur(radius: 24)                                       // iç kenar yumuşak geçsin
                .blendMode(.destinationOut)
        }
        .compositingGroup()
        .opacity(0.2 + 0.8 * level)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
