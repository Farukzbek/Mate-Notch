import AppKit
import SwiftUI

// MARK: - Ayna ışığı, iki seçenek: ekranın tüm çerçevesi ("screen") ya da notch'un kendisi ("notch") yumuşak bir ışık olur.
// İki seçenekte de ışık açıkken yerleşik ekranın parlaklığı sona kaldırılır; ışık kapanınca eski değerine döner.

final class ScreenLight {
    static let shared = ScreenLight()
    private var panel: NSPanel?
    private var savedBrightness: Float?
    private var on = false

    /// `value`: ışık açık mı; `frame`: ekran çerçevesi mi yansın (notch seçeneğinde yalnızca parlaklık yükselir).
    func set(_ value: Bool, frame: Bool) {
        guard value else { hide(); return }
        if savedBrightness == nil, let b = HUDService.readBrightness() {
            HUDService.shared.muteBrightness()
            if HUDService.setBrightness(1) { savedBrightness = b }
        }
        frame ? showFrame() : hideFrame()
    }

    private func showFrame() {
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
    }

    func hide() {
        restoreBrightness()
        hideFrame()
    }

    private func hideFrame() {
        guard on else { return }
        on = false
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

/// "Notch ışığı" seçeneğinin durumu: notch'un arka planı ve üst/alt çubuklar buna göre boyanır.
struct NotchLight: DynamicProperty {
    @ObservedObject var mirror = MirrorService.shared
    @ObservedObject var state = NotchState.shared
    @AppStorage("mirrorLight") var light = false
    @AppStorage("mirrorLightMode") var mode = "screen"       // screen: ekran çerçevesi, notch: notch'un kendisi
    @AppStorage("mirrorLightLevel") var level = 1.0
    @AppStorage("mirrorLightColor") var color = "white"

    var lit: Bool { light && mode == "notch" && state.isOpen && state.tab == .mirror && mirror.state == .running }
    var tint: Color { ScreenLightView.tint(color) }
    var strength: Double { 0.35 + 0.65 * level }
}

/// Işıklı notch üzerinde beyaz simgeler görünmez: renkleri ters çevirir (görünüm kimliği değişmeden).
struct OnNotchLight: ViewModifier {
    var light = NotchLight()
    func body(content: Content) -> some View {
        content.contrast(light.lit ? -1 : 1).hueRotation(.degrees(light.lit ? 180 : 0))
    }
}
