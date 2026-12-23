import SwiftUI
import EventKit
import AppKit
import UniformTypeIdentifiers

// MARK: - Root

enum Activity: String {
    case record, charge, timer, music, idle, privacy, download, focus
}

struct RootView: View {
    @ObservedObject var state = NotchState.shared
    @ObservedObject var media = MediaService.shared
    @ObservedObject var timer = TimerService.shared
    @ObservedObject var battery = BatteryService.shared
    @ObservedObject var capture = CaptureService.shared
    @ObservedObject var lyrics = LyricsService.shared
    @ObservedObject var clip = ClipboardService.shared
    @ObservedObject var hud = HUDService.shared
    @ObservedObject var bn = BannerService.shared
    @ObservedObject var privacy = PrivacyService.shared
    @ObservedObject var downloads = DownloadService.shared
    @ObservedObject var focus = FocusService.shared
    @ObservedObject var buddy = BuddyService.shared
    @AppStorage(BuddyKey.on) var buddyOn = false
    @AppStorage(Pref.hudStyle) var hudStyle = "bar"
    @AppStorage("hudSize") var hudSize = "normal"
    @AppStorage(Pref.liveActivities) var liveActivities = true
    @AppStorage(Pref.lyricsEnabled) var lyricsOn = false
    @AppStorage(Pref.lyricsInNotch) var lyricsInNotch = true
    @AppStorage(Pref.closedIconIdle) var closedIconIdle = false
    @AppStorage(Pref.closedIcon) var closedIconName = "equalizer"
    @AppStorage(Pref.uiScale) var uiScale = 1.0
    @AppStorage(Pref.pillLines) var pillLines = 1
    @AppStorage(Pref.bgStyle) var bgStyle = "black"
    @AppStorage(Pref.bgColor) var bgHex = "#1F2A44"
    @AppStorage(Pref.styleCollapsed) var styleCollapsed = false
    @AppStorage(Pref.glassDensity) var glassDensity = 0.35
    @AppStorage(Pref.glassClear) var glassClear = true
    @AppStorage(Pref.collapsedExtraW) var exW = 0.0
    @AppStorage(Pref.collapsedExtraH) var exH = 0.0
    var notchLight = NotchLight()

    var showPill: Bool {
        guard lyricsOn, lyricsInNotch, media.isPlaying, case .synced = lyrics.state else { return false }
        return true
    }

    var activity: Activity? {
        if capture.recording { return .record }
        if privacy.active { return .privacy }
        guard liveActivities else { return nil }
        if battery.flash { return .charge }
        if timer.running { return .timer }
        if downloads.active { return .download }
        if media.isPlaying { return .music }
        if focus.active { return .focus }
        if buddyOn || buddy.previewing { return .idle }
        if closedIconIdle && closedIconName != "none" { return .idle }
        return nil
    }

    var body: some View {
        let g = state.geometry
        let open = state.isOpen
        let banner = bn.current != nil
        let pill = !open && (showPill || clip.justCopied || hud.visible || banner)
        let extra = (clip.justCopied || hud.visible || banner) ? Layout.pillExtra(1) : Layout.pillExtra(pillLines)
        let pillW: CGFloat = hud.visible ? (hudStyle == "bar" ? 250 : hudStyle == "barOnly" ? 200 : 170) * HUDBanner.scale(hudSize) : (banner ? 330 : Layout.pillMinW)
        let u = open ? CGFloat(uiScale) : 1
        let base0 = max(40, g.notchWidth + CGFloat(exW))
        let ch = max(12, g.notchHeight + CGFloat(exH))
        let base = activity != nil ? base0 + Layout.sideW * 2 : base0
        let w = open ? Layout.openW : (pill ? max(base, pillW) : base)
        let tabExtra: CGFloat = open && state.tab == .mirror ? Layout.mirrorExtra : 0
        let h = open ? g.notchHeight / u + Layout.bodyH + tabExtra : ch + (pill ? extra : 0)

        ZStack(alignment: .top) {
            let shape = NotchShape(top: open ? 16 : 6, bottom: open ? 30 : (pill ? 18 : 11))
            if open || (styleCollapsed && bgStyle != "black") {
                NotchBackground(shape: shape, style: bgStyle, color: Color(hex: bgHex),
                                accent: media.accent, hasTrack: media.track != nil,
                                glassDensity: glassDensity, glassClear: glassClear)
            } else {
                shape.fill(Color.black)
            }
            if open && media.isPlaying && bgStyle == "black" {
                NotchShape(top: 16, bottom: 30)
                    .fill(LinearGradient(colors: [media.accent.opacity(0.30), .clear],
                                         startPoint: .topLeading, endPoint: .bottom))
                    .transition(.opacity)
            }
            if notchLight.lit {                          // "Notch ışığı": notch'un tamamı ışık olur
                shape.fill(notchLight.tint).opacity(notchLight.strength)
                    .transition(.opacity.animation(.easeInOut(duration: 0.25)))
            }
            if open {
                // Sabit boyutlu içerik: kabuk küçülürken yeniden yerleşim (layout) yapılmaz, sadece kırpılır.
                OpenContent()
                    .frame(width: Layout.openW, height: g.notchHeight / u + Layout.bodyH + tabExtra, alignment: .top)
                    .coordinateSpace(name: "notchSpace")
                    .onPreferenceChange(GuideFramesKey.self) { f in if GuideService.shared.active || GuideService.shared.frames.isEmpty { GuideService.shared.frames = f } }
                    .overlay { GuideOverlay() }
                    .overlay(alignment: .bottom) {   // notch açıkken de geri bildirim (sistem göstergesi gizliyse)
                        if hud.visible {
                            HUDBanner().frame(height: 30).fixedSize(horizontal: true, vertical: false)
                                .background(Capsule().fill(.black.opacity(0.6)))
                                .padding(.bottom, 10).transition(.opacity)
                        } else if banner {
                            BannerView().frame(height: 30).fixedSize(horizontal: true, vertical: false)
                                .background(Capsule().fill(.black.opacity(0.6)))
                                .padding(.bottom, 10).transition(.opacity)
                        }
                    }
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.08)),
                                            removal: .opacity.animation(.easeIn(duration: 0.16))))
            } else if let a = activity {
                CollapsedContent(activity: a)
                    .transition(.opacity.animation(.easeOut(duration: 0.25).delay(0.18)))
            }
            if pill {
                Group { if hud.visible { HUDBanner() } else if banner { BannerView() } else if clip.justCopied { CopiedBanner() } else { LyricPill() } }
                    .frame(height: extra)
                    .padding(.top, ch)
                    .transition(.opacity.animation(.easeOut(duration: 0.25).delay(0.18)))
            }
        }
        .onChange(of: pill) { _, v in state.pillVisible = v }
        .onChange(of: CGSize(width: w, height: h)) { _, sz in if !open { state.hotSize = sz } }
        .onChange(of: open) { _, o in if !o { state.hotSize = CGSize(width: w, height: h) } }
        .onAppear { state.hotSize = CGSize(width: w, height: h) }
        .frame(width: w, height: h, alignment: .top)
        .clipShape(NotchShape(top: open ? 16 : 6, bottom: open ? 30 : (pill ? 18 : 11)))
        .background(
            NotchShape(top: open ? 16 : 6, bottom: open ? 30 : (pill ? 18 : 11))
                .fill((open || styleCollapsed) && bgStyle == "glass" ? Color.clear : Color.black)
                .frame(width: w, height: h)
                .shadow(color: notchLight.lit ? notchLight.tint.opacity(0.75 * notchLight.strength) : .black.opacity(open ? 0.45 : 0),
                        radius: notchLight.lit ? 24 : 12, y: notchLight.lit ? 4 : 6)
        )
        .scaleEffect(u, anchor: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Açılış: hafif yaylı. Kapanış: aşım (overshoot) yok, yumuşak ve kritik sönümlü.
        .animation(open ? .spring(response: 0.42, dampingFraction: 0.8)
                        : .spring(response: 0.5, dampingFraction: 0.88), value: open)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: activity)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: pill)
        .animation(.spring(response: 0.5, dampingFraction: 0.78), value: buddyOn || buddy.previewing)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Collapsed live activities

struct CollapsedContent: View {
    let activity: Activity
    @AppStorage(Pref.showArtwork) var showArtwork = true
    @ObservedObject var state = NotchState.shared
    @ObservedObject var media = MediaService.shared
    @ObservedObject var timer = TimerService.shared
    @ObservedObject var battery = BatteryService.shared
    @ObservedObject var privacy = PrivacyService.shared
    @ObservedObject var downloads = DownloadService.shared
    @ObservedObject var focusState = FocusService.shared
    @AppStorage(Pref.collapsedExtraW) var exW = 0.0
    @AppStorage(Pref.collapsedExtraH) var exH = 0.0
    @AppStorage(BuddyKey.on) var buddyOn = false
    @ObservedObject var buddy = BuddyService.shared
    var buddyActive: Bool { buddyOn || buddy.previewing }

    var body: some View {
        let g = state.geometry
        let wing = max(24, Layout.sideW + CGFloat(exW) / 2)        // kapalı notch daralınca kanatlar da daralır
        HStack(spacing: 0) {
            left.frame(width: wing - 8, alignment: .center)
            Spacer(minLength: g.notchWidth - 16)
            right.frame(width: wing - 8, alignment: .center)
        }
        .padding(.horizontal, 8)
        .frame(height: max(12, g.notchHeight + CGFloat(exH)))
    }

    static func short(_ b: Int64) -> String {
        let mb = Double(b) / 1_048_576
        return mb >= 1024 ? String(format: "%.1fG", mb / 1024) : String(format: "%.0fM", mb)
    }

    @ViewBuilder var left: some View {
        switch activity {
        case .idle:
            Color.clear.frame(width: 1, height: 1)
        case .privacy:
            if privacy.camera { Image(systemName: "video.fill").foregroundStyle(.green).font(.system(size: 13, weight: .semibold)) }
            else { Color.clear.frame(width: 1, height: 1) }
        case .download:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue).font(.system(size: 14, weight: .semibold))
                .symbolEffect(.pulse)
        case .focus:
            Image(systemName: "moon.fill").foregroundStyle(.purple).font(.system(size: 13, weight: .semibold))
        case .music:
            SwapArtwork(image: showArtwork ? media.artwork : nil, side: 22, radius: 6, style: .flip, noteSize: 11)
        case .record:
            Image(systemName: "record.circle.fill").foregroundStyle(.red).font(.system(size: 14, weight: .semibold))
        case .timer:
            Image(systemName: "timer").foregroundStyle(.orange).font(.system(size: 14, weight: .semibold))
        case .charge:
            Image(systemName: "bolt.fill").foregroundStyle(.green).font(.system(size: 14, weight: .bold))
        }
    }

    @ViewBuilder var right: some View {
        switch activity {
        case .music:
            if buddyActive { BuddyView() }             // maskot açıkken müzik göstergesinin (equalizer) yerini alır
            else {
                HStack(spacing: 4) {                   // Odak açıksa ay simgesi müzik göstergesinin yanında
                    if focusState.active { Image(systemName: "moon.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.purple) }
                    ClosedIconView(playing: media.isPlaying, color: media.accent)
                }
            }
        case .idle:
            if buddyActive { BuddyView() } else { ClosedIconView(playing: false, color: .white.opacity(0.65)) }
        case .privacy:
            if privacy.mic { Image(systemName: "mic.fill").foregroundStyle(.orange).font(.system(size: 13, weight: .semibold)) }
            else { Color.clear.frame(width: 1, height: 1) }
        case .download:
            Text(Self.short(downloads.bytes)).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.blue)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        case .focus: Color.clear.frame(width: 1, height: 1)
        case .record:
            Text("KAYIT").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(.red)
        case .timer:
            Text(timer.label).font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit().foregroundStyle(.orange)
        case .charge:
            Text("\(battery.level)%").font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.green)
        }
    }
}

/// Çekirdek animasyon (CALayer) ile çizilir: animasyon çizim sunucusunda döner, uygulama CPU'su ~0.
struct ClosedIconView: View {
    let playing: Bool
    let color: Color
    @AppStorage(Pref.closedIcon) var name = "equalizer"

    var body: some View {
        let icon = ClosedIcon(rawValue: name) ?? .equalizer
        switch icon {
        case .equalizer: Equalizer(active: playing, color: color)
        case .none: Color.clear.frame(width: 1, height: 1)
        default:
            Image(systemName: icon.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .symbolEffect(.variableColor.iterative.reversing, isActive: playing && icon == .waveform)
                .symbolEffect(.pulse, isActive: playing && icon != .waveform)
        }
    }
}

struct Equalizer: NSViewRepresentable {
    let active: Bool
    let color: Color
    func makeNSView(context: Context) -> EQView { EQView() }
    func updateNSView(_ v: EQView, context: Context) { v.update(active: active, color: NSColor(color)) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: EQView, context: Context) -> CGSize? { CGSize(width: 21, height: 20) }
}

final class EQView: NSView {
    private var bars: [CALayer] = []
    private var isActive = false
    private let peaks: [CGFloat] = [17, 11, 18, 13]
    private let durations: [Double] = [0.42, 0.51, 0.36, 0.60]

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for _ in 0..<4 {
            let l = CALayer(); l.cornerRadius = 1.5
            layer?.addSublayer(l); bars.append(l)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        for (i, l) in bars.enumerated() {
            l.bounds = CGRect(x: 0, y: 0, width: 3, height: 5)
            l.position = CGPoint(x: 1.5 + CGFloat(i) * 5.5, y: bounds.midY)
        }
        apply()
    }

    func update(active: Bool, color: NSColor) {
        for l in bars { l.backgroundColor = color.withAlphaComponent(0.95).cgColor }
        guard active != isActive || bars.first?.animation(forKey: "eq") == nil && active else { return }
        isActive = active
        apply()
    }

    private func apply() {
        for (i, l) in bars.enumerated() {
            l.removeAnimation(forKey: "eq")
            guard isActive else { continue }
            let a = CABasicAnimation(keyPath: "bounds.size.height")
            a.fromValue = 5; a.toValue = peaks[i]
            a.duration = durations[i]; a.autoreverses = true; a.repeatCount = .infinity
            a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            l.add(a, forKey: "eq")
        }
    }
}

// MARK: - Open content

struct OpenContent: View {
    @ObservedObject var state = NotchState.shared
    @ObservedObject var battery = BatteryService.shared
    @AppStorage(Pref.showShelf) var showShelf = true
    @AppStorage(Pref.showClipboard) var showClipboard = true
    @AppStorage(Pref.showTimer) var showTimer = true
    @AppStorage(Pref.showStats) var showStats = true
    @AppStorage(Pref.showAI) var showAI = true
    @AppStorage("showNotes") var showNotes = true
    @AppStorage("showMixer") var showMixer = true
    @AppStorage("showMirror") var showMirror = true
    @AppStorage("showShortcutsTab") var showShortcutsTab = true
    @AppStorage("showNowlight") var showNowlight = false
    @AppStorage(Pref.headerDeviceBattery) var headerDeviceBattery = true
    @ObservedObject var deviceBattery = DeviceBatteryService.shared
    @AppStorage(Pref.uiScale) var uiScale = 1.0

    var tabs: [Tab] { _ = (showShelf, showClipboard, showTimer, showStats, showAI, showNotes, showMixer, showMirror, showShortcutsTab, showNowlight); return Tab.visible().filter { $0 != .ai && $0 != .batteries && !Tab.bottomTabs.contains($0) } }

    var body: some View {
        let g = state.geometry
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(tabs) { t in
                        TabButton(tab: t, selected: state.tab == t, leading: t == tabs.first) {
                            withAnimation(.snappy(duration: 0.25)) { state.tab = t }
                        }
                        .guideTarget("tab." + t.rawValue)
                    }
                }
                .guideTarget("tabs")
                Spacer(minLength: g.hasNotch ? (g.notchWidth + 8) / CGFloat(uiScale) : 12)
                HStack(spacing: 10) {
                    if state.tab == .lights { NowlightEditButton() }
                    if showAI {
                        Button { withAnimation(.snappy(duration: 0.25)) { state.tab = .ai } } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(state.tab == .ai ? Color.white : .white.opacity(0.5))
                        }.buttonStyle(.plain).morph(L("Yapay Zeka")).guideTarget("ai")
                    }
                    Button { SettingsWindow.show() } label: {
                        Image(systemName: "gearshape.fill").foregroundStyle(.white.opacity(0.5))
                    }.buttonStyle(.plain).morph(L("Ayarlar")).guideTarget("settings")
                    HeaderBattery().guideTarget("battery")
                }
                .font(.system(size: 12))
            }
            .padding(.horizontal, 26)
            .frame(height: g.notchHeight / CGFloat(uiScale))
            .modifier(OnNotchLight())
            .zIndex(5)   // etiketler gövdenin üstünde çizilsin

            Group {
                switch state.tab {
                case .home: HomeView()
                case .ai: AIView()
                case .batteries: BatteriesView()
                case .shelf: ShelfView()
                case .clipboard: ClipboardView()
                case .timer: TimerView()
                case .stats: StatsView()
                case .notes: NotesView()
                case .mixer: MixerView()
                case .mirror: MirrorView()
                case .shortcuts: ShortcutsTabView()
                case .lights: NowlightTabView()
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 8)
            .padding(.top, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(state.tab)
            .transition(.opacity)

            // Alt sekme çubuğu: Notlar, Mikser ve sonradan eklenecek sekmeler
            let bottom = Tab.bottomTabs.filter { Tab.visible().contains($0) }
            if !bottom.isEmpty {
                HStack(spacing: 6) {
                    ForEach(bottom) { t in
                        TabButton(tab: t, selected: state.tab == t) {
                            withAnimation(.snappy(duration: 0.25)) { state.tab = t }
                        }
                        .guideTarget("bottom." + t.rawValue)
                    }
                }
                .frame(maxWidth: .infinity).frame(height: 26)
                .modifier(OnNotchLight())
                .padding(.bottom, 10)
                .zIndex(5)
            }
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Home

struct HomeView: View {
    @AppStorage(Pref.showCalendar) var showCalendar = true
    @AppStorage(Pref.calDate) var calDate = true
    @AppStorage(Pref.calEvent) var calEvent = true
    @AppStorage(Pref.qbCaffeinate) var qbCaffeinate = true
    @AppStorage(Pref.qbTimer) var qbTimer = true
    @AppStorage(Pref.qbCapture) var qbCapture = true
    @AppStorage(Pref.qbColor) var qbColor = true
    @AppStorage(Pref.qbShortcuts) var qbShortcuts = true

    @AppStorage(Pref.weatherEnabled) var weatherOn = false

    var hasSide: Bool { (showCalendar && (calDate || calEvent)) || weatherOn || qbCaffeinate || qbTimer || qbCapture || qbColor || qbShortcuts }

    var body: some View {
        HStack(spacing: 20) {
            MediaCard().frame(maxWidth: .infinity).layoutPriority(0).guideTarget("media")
            if hasSide { SideColumn().frame(width: 136).layoutPriority(1).guideTarget("side") }          // dar yan kolon: sözlere daha çok yer
        }
        .frame(maxWidth: .infinity)
        .mask { Rectangle().padding(.bottom, -44) }       // yanlara taşmayı kırpar; alta 44 pt pay: kapağın altındaki eşzamanlama kapsülü görünsün
    }
}

struct MediaCard: View {
    @AppStorage(Pref.showArtwork) var showArtwork = true
    @ObservedObject var media = MediaService.shared
    @State private var dragFraction: Double?

    var body: some View {
        if let t = media.track {
            HStack(alignment: .top, spacing: 16) {
                if showArtwork {
                SwapArtwork(image: media.artwork, side: 128, radius: 14, style: .dim, noteSize: 28)
                .shadow(color: media.accent.opacity(0.5), radius: 14, y: 4)
                .animation(.easeInOut(duration: 0.6), value: media.accent)
                .scaleEffect(media.isPlaying ? 1 : 0.92)
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: media.isPlaying)
                .overlay(alignment: .bottom) {
                    SyncAdjust(width: 128).offset(y: 32)          // söz eşzamanlama: albüm kapağının altında (yerleşimi değiştirmez)
                }
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(t.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(t.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                        Spacer(minLength: 0)
                        ResyncButton()                   // sözler elle kaydırılınca çıkar: çalan satıra döner
                        if !showArtwork { SyncAdjust() }     // kapak kapalıysa söz eşzamanlama burada
                    }
                    .frame(height: 16)
                    CardLyric().padding(.top, 5)
                    Spacer(minLength: 2)
                    scrubber(t)
                    HStack(spacing: 0) {
                        HStack(spacing: 2) {
                            OutputPickerButton().frame(width: 24, height: 24)
                            SleepTimerButton().frame(width: 24, height: 24)
                            LikeButton().frame(width: 24, height: 24)
                        }.frame(width: 74, alignment: .leading)
                        HStack(spacing: 16) {
                        Button { media.previous() } label: { Image(systemName: "backward.fill") }.tip(L("Önceki"), .top)
                        Button { media.togglePlay() } label: {
                            Image(systemName: media.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 20))
                        }.tip(media.isPlaying ? "Duraklat" : L("Oynat"), .top)
                        Button { media.next() } label: { Image(systemName: "forward.fill") }.tip(L("Sonraki"), .top)
                        }
                        .padding(.leading, 6)
                        Spacer(minLength: 6)
                        LyricsToggle()
                    }
                    .buttonStyle(PressStyle())
                    .font(.system(size: 15))
                }
                .frame(height: 128, alignment: .top)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "music.note.list").font(.system(size: 26)).foregroundStyle(.white.opacity(0.35))
                Text("Müzik çalmıyor").font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
                Text("Apple Music veya Spotify aç").font(.system(size: 10)).foregroundStyle(.white.opacity(0.25))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    func scrubber(_ t: Track) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let pos = media.position
            let frac = dragFraction ?? (t.duration > 0 ? pos / t.duration : 0)
            HStack(spacing: 8) {
                Text(formatTime(frac * t.duration)).frame(width: 32, alignment: .leading)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(.white).frame(width: max(4, geo.size.width * frac))
                    }
                    .frame(height: dragFraction == nil ? 4 : 7)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { dragFraction = min(1, max(0, $0.location.x / geo.size.width)) }
                        .onEnded { v in
                            let f = min(1, max(0, v.location.x / geo.size.width))
                            media.seek(to: f * t.duration)
                            dragFraction = nil
                        })
                    .animation(.snappy(duration: 0.15), value: dragFraction == nil)
                }
                .frame(height: 12)
                Text(formatTime(t.duration)).frame(width: 32, alignment: .trailing)
            }
            .font(.system(size: 9, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.45))
        }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.82 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct SideColumn: View {
    @ObservedObject var weather = WeatherService.shared
    @AppStorage(Pref.weatherEnabled) var weatherOn = false
    @AppStorage("weatherUnit") var weatherUnit = "c"
    @ObservedObject var capture = CaptureService.shared
    @AppStorage(Pref.captureMode) var captureMode = "area"
    @AppStorage(Pref.showCalendar) var showCalendar = true
    @AppStorage(Pref.calDate) var calDate = true
    @AppStorage(Pref.calEvent) var calEvent = true
    @AppStorage(Pref.qbCaffeinate) var qbCaffeinate = true
    @AppStorage(Pref.qbTimer) var qbTimer = true
    @AppStorage(Pref.qbCapture) var qbCapture = true
    @AppStorage(Pref.qbColor) var qbColor = true
    @AppStorage(Pref.qbShortcuts) var qbShortcuts = true
    @ObservedObject var cal = CalendarService.shared
    @ObservedObject var caf = CaffeinateService.shared
    @ObservedObject var timer = TimerService.shared

    static func fmt(_ d: Date, _ pattern: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: Loc.code); f.dateFormat = pattern
        return f.string(from: d)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showCalendar && (calDate || calEvent) {
                VStack(alignment: .leading, spacing: 5) {
                    if calDate {
                        TimelineView(.periodic(from: .now, by: 60)) { ctx in
                            HStack(spacing: 7) {
                                Text(Self.fmt(ctx.date, "d"))
                                    .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(Self.fmt(ctx.date, "EEEE")).font(.system(size: 11, weight: .semibold))
                                    Text(Self.fmt(ctx.date, "MMMM yyyy")).font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                            }
                        }
                    } else {
                        Label("Sıradaki", systemImage: "calendar")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                    }
                    if calEvent { eventRow }
                    weatherLine
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.07)))
            }

            if !(showCalendar && (calDate || calEvent)), weatherOn, weather.temp != nil {
                weatherLine
                    .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.07)))
            }
            if qbCaffeinate || qbTimer || qbCapture || qbColor || qbShortcuts {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                    if qbCaffeinate {
                        QuickButton(icon: "cup.and.saucer.fill", on: caf.active, tint: .orange, help: L("Uyanık tut")) { caf.toggle() }
                    }
                    if qbTimer {
                        QuickButton(icon: "timer", on: timer.running, tint: .orange, help: "25 dk odak") {
                            if timer.running { timer.pause() } else { timer.set(minutes: 25); timer.start() }
                        }
                    }
                    if qbShortcuts && ShortcutsService.available {
                        QuickButton(icon: "bolt.fill", on: false, tint: .yellow, help: L("Kısayollar")) { ShortcutsService.showMenu() }
                    }
                    if qbColor {
                        QuickButton(icon: "eyedropper", on: false, tint: .pink, help: L("Renk seç")) { ColorPickService.shared.pick() }
                    }
                    if qbCapture {
                        QuickButton(icon: CaptureService.icon(captureMode, recording: capture.recording),
                                    on: capture.recording, tint: .red,
                                    help: CaptureService.label(captureMode, recording: capture.recording)) { capture.run() }
                    }
                }
            }
        }
    }

    /// Hava durumu: tek satır (takvim kartının içinde); yan kolonu kısa tutar.
    @ViewBuilder var weatherLine: some View {
        if weatherOn, let t = weather.temp {
            HStack(spacing: 5) {
                Image(systemName: weather.symbol).symbolRenderingMode(.multicolor).font(.system(size: 12))
                Text("\(weatherUnit == "f" ? Int((Double(t) * 9 / 5 + 32).rounded()) : t)°").font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
                Text(weather.city.components(separatedBy: ",").first ?? "").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder var eventRow: some View {
        if let e = cal.events.first {
            HStack(spacing: 7) {
                Capsule().fill(Color(cgColor: e.calendar.cgColor)).frame(width: 3, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.title ?? "Etkinlik").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(eventTime(e)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
                }
                if let url = CalendarService.meetingURL(e) {
                    Button { NSWorkspace.shared.open(url) } label: {
                        Image(systemName: "video.fill").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.black).frame(width: 24, height: 20)
                            .background(Capsule().fill(.green))
                    }.buttonStyle(PressStyle()).morph(L("Katıl"))
                }
            }
        } else {
            Text(cal.denied ? "Takvim izni yok" : "Yaklaşan etkinlik yok")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.35)).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    func eventTime(_ e: EKEventAlias) -> String {
        let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none
        if e.startDate <= Date() { return L("Şimdi · \(f.string(from: e.endDate)) bitiş") }
        let mins = Int(e.startDate.timeIntervalSinceNow / 60)
        if mins < 60 { return "\(mins) dk sonra" }
        return f.string(from: e.startDate)
    }
}

struct QuickButton: View {
    let icon: String
    let on: Bool
    let tint: Color
    let help: String      // üzerine gelince simgenin yerini alan yazı
    var height: CGFloat = 30
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                    .opacity(hovering ? 0 : 1).scaleEffect(hovering ? 0.5 : 1)
                Text(help).font(.system(size: 10, weight: .semibold))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75)
                    .padding(.horizontal, 4)
                    .opacity(hovering ? 1 : 0).scaleEffect(hovering ? 1 : 0.6)
            }
            .frame(maxWidth: .infinity).frame(height: height)
            .foregroundStyle(on ? .black : .white.opacity(0.85))
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? tint : .white.opacity(hovering ? 0.16 : 0.1)))
        }
        .buttonStyle(PressStyle())
        .background(HoverTracker { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { hovering = h } })
    }
}

// MARK: - Shelf

struct ShelfView: View {
    @ObservedObject var shelf = ShelfService.shared
    var body: some View {
        HStack(spacing: 12) {
            ShelfZone()
            AirDropZone()
        }
    }
}

/// Dosyayı buraya sürükle → AirDrop alıcı seçicisi açılır. Tıklayınca raftaki tüm dosyalar gönderilir.
struct AirDropZone: View {
    @ObservedObject var shelf = ShelfService.shared
    @ObservedObject var state = NotchState.shared
    @State private var dropTargeted = false
    private var targeted: Bool { dropTargeted || state.airdropHover }
    @State private var hovering = false

    var body: some View {
        // Düğme (Button) yok: tıklama ve sürükle-bırak, en üstteki AppKit hedefi (FileDropTarget) tarafından karşılanır.
        // Arkada kalan bir hedef, üstündeki düğme yüzünden sürüklemeyi hiç alamıyordu.
        ZStack {
            VStack(spacing: 7) {
                AirDropGlyph()
                    .foregroundStyle(targeted ? .white : Color(red: 0.35, green: 0.70, blue: 1.0))
                    .frame(width: 40, height: 40)
                    .scaleEffect(targeted ? 1.18 : 1)
                Text("AirDrop").font(.system(size: 12, weight: .semibold))
                Text(shelf.urls.isEmpty ? "Dosyayı buraya sürükle" : (hovering ? "Raftakileri gönder" : L("Buraya sürükle\nveya tıkla")))
                    .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
                    .multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(width: 118).frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(targeted ? Color(red: 0.1, green: 0.45, blue: 0.95).opacity(0.55)
                                   : Color(red: 0.1, green: 0.45, blue: 0.95).opacity(hovering ? 0.22 : 0.14))
            )
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color(red: 0.35, green: 0.70, blue: 1.0).opacity(targeted ? 0.9 : 0.35), lineWidth: 1.2))
        }
        .frame(width: 118).frame(maxHeight: .infinity)
        .onHover { h in withAnimation(.snappy(duration: 0.15)) { hovering = h } }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: targeted)
        .overlay(FileDropTarget(name: "airdrop", onTargeted: { dropTargeted = $0 },
                                onDrop: { AirDrop.send($0) },
                                onClick: { AirDrop.send(shelf.urls) }))
    }
}

/// Dosya bırakma alanı (AppKit NSDraggingDestination): SwiftUI'nin onDrop'una göre nonactivating panelde daha güvenilir.
/// Sürüklenen dosya adreslerini doğrudan sürükleme panosundan okur.
struct FileDropTarget: NSViewRepresentable {
    var name = ""
    var onTargeted: (Bool) -> Void
    var onDrop: ([URL]) -> Void
    var onClick: (() -> Void)? = nil
    func makeNSView(context: Context) -> DropView {
        let v = DropView(); v.onTargeted = onTargeted; v.onDrop = onDrop; v.onClick = onClick
        if name == "airdrop" { DropView.airdrop = v }
        return v
    }
    func updateNSView(_ v: DropView, context: Context) { v.onTargeted = onTargeted; v.onDrop = onDrop; v.onClick = onClick }
}

final class DropView: NSView {
    /// AirDrop kutusunun görünümü: sürükleme izleyicisi imlecin bunun üstünde olup olmadığına bakar.
    static weak var airdrop: DropView?
    var screenRect: NSRect? {
        guard let w = window else { return nil }
        return w.convertToScreen(convert(bounds, to: nil))
    }
    var onTargeted: ((Bool) -> Void)?
    var onDrop: (([URL]) -> Void)?
    var onClick: (() -> Void)?

    override init(frame: NSRect) { super.init(frame: frame); registerForDraggedTypes([.fileURL]) }
    required init?(coder: NSCoder) { fatalError() }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !urls(sender).isEmpty else { return [] }
        onTargeted?(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func mouseDown(with event: NSEvent) { if let c = onClick { c() } else { super.mouseDown(with: event) } }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draggingExited(_ sender: NSDraggingInfo?) { onTargeted?(false) }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onTargeted?(false)
        let list = urls(sender)
        guard !list.isEmpty else { return false }
        DispatchQueue.main.async { self.onDrop?(list) }
        return true
    }
}

/// AirDrop halkaları (SF Symbols'te yok): merkez nokta + altı açık iki halka.
struct AirDropGlyph: View {
    var body: some View {
        ZStack {
            Circle().frame(width: 7, height: 7)
            Circle().trim(from: 0.09, to: 0.91).stroke(style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                .frame(width: 22, height: 22).rotationEffect(.degrees(90))
            Circle().trim(from: 0.09, to: 0.91).stroke(style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                .frame(width: 38, height: 38).rotationEffect(.degrees(90))
        }
    }
}

struct ShelfZone: View {
    @ObservedObject var shelf = ShelfService.shared
    @State private var targeted = false
    @State private var keyMonitor: Any?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(targeted ? Color.accentColor : .white.opacity(0.18))
                .background(RoundedRectangle(cornerRadius: 16).fill(targeted ? Color.accentColor.opacity(0.12) : .clear))
            if shelf.urls.isEmpty {
                VStack(spacing: 5) {
                    Image(systemName: "arrow.down.doc").font(.system(size: 24))
                    Text("Dosyaları buraya sürükle").font(.system(size: 12))
                    Text("Sonra istediğin yere geri sürükle").font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                }.foregroundStyle(.white.opacity(0.5))
            } else {
                VStack(spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(shelf.urls, id: \.self) { u in ShelfItem(url: u) }
                        }.padding(12)
                    }
                    .frame(maxHeight: .infinity)
                    // Temizle düğmesi rafın en altında, içeriklerden ayrı
                    HStack {
                        Text("\(shelf.urls.count) dosya").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                        Spacer()
                        Button { withAnimation(.snappy) { shelf.clear() } } label: {
                            Label("Rafı temizle", systemImage: "trash").font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 10).frame(height: 22)
                                .background(Capsule().fill(.white.opacity(0.1)))
                        }.buttonStyle(PressStyle())
                    }
                    .padding(.horizontal, 12).padding(.bottom, 8)
                }
            }
        }
        .background(FileDropTarget(onTargeted: { targeted = $0 }, onDrop: { shelf.add($0) }))
        .contentShape(Rectangle())
        .onTapGesture { shelf.selected = nil }
        .onAppear { installKeys() }
        .onDisappear { if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil } }
    }

    /// Boşluk: seçili dosyanın Hızlı Bakış'ı; ←/→: seçimi kaydır; Esc: seçimi bırak.
    private func installKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard NotchState.shared.isOpen, NotchState.shared.tab == .shelf, !shelf.urls.isEmpty else { return e }
            if e.window is NSPanel, e.window?.firstResponder is NSTextView { return e }
            let list = shelf.urls
            let i = shelf.selected.flatMap { list.firstIndex(of: $0) }
            switch e.keyCode {
            case 49:      // Space
                guard let s = shelf.selected else { return e }
                ShelfPreview.shared.toggle(items: list, current: s); return nil
            case 123, 124:    // ← →
                let n = e.keyCode == 124 ? (i.map { min(list.count - 1, $0 + 1) } ?? 0) : (i.map { max(0, $0 - 1) } ?? list.count - 1)
                shelf.selected = list[n]; return nil
            case 53:
                if shelf.selected != nil { shelf.selected = nil; return nil }
                return e
            default: return e
            }
        }
    }
}

struct ShelfItem: View {
    let url: URL
    @ObservedObject var shelf = ShelfService.shared
    @State private var thumb: NSImage?
    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let t = thumb {
                    Image(nsImage: t).resizable().scaledToFill().frame(width: 46, height: 46).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 0.8))
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 46, height: 46)
                }
            }
            .task(id: url) { thumb = await Thumbnails.image(for: url) }
            Text(url.lastPathComponent).font(.system(size: 10)).lineLimit(1).frame(width: 68)
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color.accentColor.opacity(shelf.selected == url ? 0.28 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
            .stroke(Color.accentColor.opacity(shelf.selected == url ? 0.9 : 0), lineWidth: 1.2))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onTapGesture { shelf.selected = url }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .contextMenu {
            Button("Aç") { NSWorkspace.shared.open(url) }
            Button("Hızlı Bakış") { QuickLook.preview(url) }
            if FileTools.isImage(url) {
                Button("İşaretle…") { MarkupWindow.show(url: url) }
                Menu("Dönüştür") {
                    Button("PNG") { FileTools.convert(url, to: .png) }
                    Button("JPEG") { FileTools.convert(url, to: .jpeg) }
                    Button("HEIC") { FileTools.convert(url, to: .heic) }
                    Button("TIFF") { FileTools.convert(url, to: .tiff) }
                    Divider()
                    Button("Yarı boyuta küçült") { FileTools.convert(url, to: UTType(filenameExtension: url.pathExtension) ?? .png, scale: 0.5, suffix: " (küçük)") }
                    Button("Dörtte bire küçült") { FileTools.convert(url, to: UTType(filenameExtension: url.pathExtension) ?? .png, scale: 0.25, suffix: " (çok küçük)") }
                }
            }
            Divider()
            Button("Dosyayı panoya kopyala") { NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects([url as NSURL]) }
            Button("Yolu kopyala") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url.path, forType: .string) }
            Button("Finder'da göster") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("AirDrop ile gönder") { AirDrop.send([url]) }
            Divider()
            Button("Raftan kaldır") { shelf.remove(url) }
        }
    }
}

// MARK: - Clipboard

struct CopiedBanner: View {
    @ObservedObject var clip = ClipboardService.shared
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text("Kopyalandı").fontWeight(.semibold).foregroundStyle(.white)
            if let c = clip.lastColor {
                Circle().fill(c).frame(width: 12, height: 12).overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 1))
            }
            if !clip.lastPreview.isEmpty {
                Text(clip.lastPreview).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
            }
        }
        .font(.system(size: 12, design: .rounded))
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ClipboardView: View {
    @ObservedObject var clip = ClipboardService.shared
    @State private var copied: UUID?
    @State private var query = ""
    @FocusState private var searchFocus: Bool
    private var shown: [ClipItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? clip.items : clip.items.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        if clip.items.isEmpty {
            VStack(spacing: 5) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 24))
                Text("Kopyaladıkların burada görünür").font(.system(size: 12))
                Text("Şifre yöneticisi kopyaları kaydedilmez").font(.system(size: 10)).foregroundStyle(.white.opacity(0.3))
            }.foregroundStyle(.white.opacity(0.45)).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 6) {
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass").font(.system(size: 9))
                        TextField("Ara", text: $query).textFieldStyle(.plain).font(.system(size: 11)).focused($searchFocus)
                    }
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.horizontal, 8).frame(width: 130, height: 20)
                    .background(Capsule().fill(.white.opacity(0.08)))
                    Text("\(shown.count) öğe").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                    Spacer()
                    Button { withAnimation(.snappy) { clip.clear() } } label: {
                        Label("Tümünü sil", systemImage: "trash").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }.buttonStyle(PressStyle())
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 5) {
                        ForEach(shown) { item in
                            ClipRow(item: item, copied: $copied)
                                .transition(.asymmetric(insertion: .opacity,
                                                        removal: .opacity.combined(with: .move(edge: .trailing))))
                        }
                    }
                    .animation(.snappy(duration: 0.25), value: clip.items)
                }
            }
            .onChange(of: searchFocus) { _, f in NotchState.shared.inputFocused = f }
            .onDisappear { NotchState.shared.inputFocused = false }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    @Binding var copied: UUID?
    @ObservedObject var clip = ClipboardService.shared
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button {
                clip.copy(item)
                copied = item.id
                let id = item.id
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if copied == id { copied = nil } }
            } label: {
                let isCopied = copied == item.id
                HStack {
                    // Yazı küçülüp yerine "Kopyalandı" gelir; süre dolunca isim geri büyür
                    ZStack(alignment: .leading) {
                        Text(item.text.replacingOccurrences(of: "\n", with: " ")).lineLimit(1).font(.system(size: 12))
                            .scaleEffect(isCopied ? 0.5 : 1, anchor: .leading).opacity(isCopied ? 0 : 1)
                        Label("Kopyalandı", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.green)
                            .scaleEffect(isCopied ? 1 : 0.5, anchor: .leading).opacity(isCopied ? 1 : 0)
                    }
                    Spacer()
                    if !hovering && !isCopied {
                        Text(item.date, style: .relative).font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.78), value: copied)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            if item.pinned && !hovering {
                Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
            }
            if hovering {
                Button { withAnimation(.snappy(duration: 0.25)) { clip.togglePin(item) } } label: {
                    Image(systemName: item.pinned ? "pin.slash.fill" : "pin.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(PressStyle())
                .morph(item.pinned ? L("Sabitlemeyi kaldır") : L("Sabitle"))
                Button { withAnimation(.snappy(duration: 0.25)) { clip.remove(item) } } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(PressStyle())
                .morph(L("Sil"))
                .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 10).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(hovering ? 0.13 : 0.07)))
        .background(HoverTracker { h in withAnimation(.snappy(duration: 0.15)) { hovering = h } })
        .contextMenu {
            Menu("Yapay zeka ile…") {
                ForEach([AIAction.summarize, .fix, .rewrite, .toTR, .toEN, .explain]) { a in
                    Button(a.title) { AIState.shared.start(a, text: item.text) }
                }
            }
            Divider()
            Button(item.pinned ? "Sabitlemeyi kaldır" : "Sabitle") { clip.togglePin(item) }
            Button("Sil", role: .destructive) { clip.remove(item) }
            Button("Tümünü sil", role: .destructive) { clip.clear() }
        }
    }
}

// MARK: - Timer

struct TimerView: View {
    @ObservedObject var timer = TimerService.shared
    var body: some View {
        HStack(spacing: 28) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                Circle().trim(from: 0, to: timer.total > 0 ? timer.remaining / timer.total : 0)
                    .stroke(timer.pomodoro && timer.phaseBreak ? Color.green : Color.orange, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.remaining)
                    .animation(.smooth(duration: 0.5), value: timer.phaseBreak)
                Text(timer.label).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    if timer.pomodoro {
                        Group {
                        Label(timer.phaseBreak ? L("Mola") : L("Odak"), systemImage: timer.phaseBreak ? "cup.and.saucer.fill" : "brain.head.profile")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(timer.phaseBreak ? .green : .orange)
                            .padding(.horizontal, 10).frame(height: 26)
                            .background(Capsule().fill(.white.opacity(0.09)))
                        Text("\(timer.round % 4)/4").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                        }.transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .leading)))
                    } else {
                        HStack(spacing: 8) {
                        ForEach([5, 10, 25, 45], id: \.self) { m in
                            Button("\(m) dk") { timer.set(minutes: m) }
                                .buttonStyle(PressStyle()).font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 10).frame(height: 26)
                                .background(Capsule().fill(.white.opacity(Int(timer.total / 60) == m ? 0.22 : 0.09)))
                        }
                        }.transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .leading)))
                    }
                    Button { withAnimation(.smooth(duration: 0.5)) { timer.pomodoro.toggle() } } label: {
                        Image(systemName: "repeat").font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(timer.pomodoro ? Color.orange : .white.opacity(0.09)))
                            .foregroundStyle(timer.pomodoro ? .black : .white.opacity(0.8))
                    }.buttonStyle(PressStyle()).tip(L("Pomodoro (25 dk odak / 5 dk mola)"), .top)
                }
                HStack(spacing: 10) {
                    Button { timer.running ? timer.pause() : timer.start() } label: {
                        Label(timer.running ? "Duraklat" : "Başlat", systemImage: timer.running ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 16).frame(height: 32)
                            .background(Capsule().fill(Color.orange)).foregroundStyle(.black)
                    }.buttonStyle(PressStyle())
                    Button { timer.reset() } label: {
                        Image(systemName: "arrow.counterclockwise").frame(width: 32, height: 32)
                            .background(Circle().fill(.white.opacity(0.1)))
                    }.buttonStyle(PressStyle()).tip(L("Sıfırla"), .top)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Stats

struct StatsView: View {
    @ObservedObject var stats = StatsService.shared
    var body: some View {
        VStack(spacing: 8) {
            top
            WorldClockStrip()
        }
        .onAppear { stats.retain() }
        .onDisappear { stats.release() }
    }

    /// Birim: "bits" (Mbps, hız testleriyle aynı) ya da "bytes" (MB/s).
    static func speed(_ b: Double) -> String {
        if UserDefaults.standard.string(forKey: "netUnit") == "bytes" {
            return b >= 1_048_576 ? String(format: "%.1f MB/s", b / 1_048_576) : String(format: "%.0f KB/s", b / 1024)
        }
        let bits = b * 8
        return bits >= 1_000_000 ? String(format: "%.1f Mbps", bits / 1_000_000) : String(format: "%.0f Kbps", bits / 1000)
    }

    var network: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AĞ").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
            Spacer(minLength: 4)
            netRow(icon: "arrow.down", title: L("İndirme"), value: stats.netDown, color: Color(red: 0.4, green: 0.8, blue: 1))
            Spacer(minLength: 6)
            netRow(icon: "arrow.up", title: L("Yükleme"), value: stats.netUp, color: Color(red: 1, green: 0.7, blue: 0.4))
        }
        .padding(10).frame(width: 128).frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.07)))
    }

    func netRow(icon: String, title: String, value: Double, color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(color).frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
                Text(Self.speed(value)).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    var top: some View {
        HStack(spacing: 14) {
            network
            ring(L("İŞLEMCİ"), stats.cpu, .green)
            ring("BELLEK", stats.mem, .blue)
            ring(L("DİSK"), stats.disk, .purple)
            VStack(alignment: .leading, spacing: 4) {
                Text("CPU GEÇMİŞİ").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
                Sparkline(values: stats.cpuHistory).stroke(Color.green, lineWidth: 1.8)
                    .frame(maxHeight: .infinity)
            }
            .padding(10).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.07)))
            .overlay(alignment: .topTrailing) {
                Button { CleanerWindow.show() } label: {
                    Label("Önbellek temizle", systemImage: "sparkles").font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 9).frame(height: 22)
                        .background(Capsule().fill(.white.opacity(0.12)))
                }
                .buttonStyle(PressStyle()).padding(7)
            }
        }
    }

    func ring(_ title: String, _ v: Double, _ c: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 6)
                Circle().trim(from: 0, to: v).stroke(c, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90)).animation(.easeOut(duration: 0.6), value: v)
                Text("\(Int(v * 100))%").font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
            }.frame(width: 66, height: 66)
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
        }
    }
}

struct Sparkline: Shape {
    var values: [Double]
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard values.count > 1 else { return p }
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: r.maxY - r.height * CGFloat(v))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}

// MARK: - Settings

struct SettingsView: View {
    @AppStorage(Pref.openOnHover) var openOnHover = true
    @AppStorage(Pref.hoverDelay) var hoverDelay = 0.15
    @AppStorage(Pref.closeDelay) var closeDelay = 0.18
    @AppStorage(Pref.hotPadding) var hotPadding = 0.0
    @AppStorage(Pref.liveActivities) var live = true
    @AppStorage(Pref.haptics) var haptics = true
    @AppStorage(Pref.showShelf) var showShelf = true
    @AppStorage(Pref.showClipboard) var showClipboard = true
    @AppStorage(Pref.showTimer) var showTimer = true
    @AppStorage(Pref.meetingAlert) var meetingAlert = true
    @AppStorage("shelfExpireDays") var shelfExpire = 0
    @AppStorage("clipLimit") var clipLimit = 30
    @AppStorage("clipExpireHours") var clipExpireHours = 0
    @AppStorage("hudSize") var hudSize = "normal"
    @AppStorage("hudTint") var hudTint = "white"
    @AppStorage("weatherUnit") var weatherUnit = "c"
    @AppStorage(Pref.weatherCity) var weatherCity = ""
    @AppStorage(Pref.showStats) var showStats = true
    @AppStorage("showNotes") var showNotes = true
    @AppStorage("showMixer") var showMixer = true
    @AppStorage("showMirror") var showMirror = true
    @AppStorage("showShortcutsTab") var showShortcutsTab = true
    @AppStorage("showNowlight") var showNowlight = false
    @AppStorage(Pref.showAI) var showAI = true
    @AppStorage("netUnit") var netUnit = "bits"
    @AppStorage("clock1") var clock1 = ""
    @AppStorage("clock2") var clock2 = ""
    @AppStorage("clock3") var clock3 = ""
    @AppStorage(Pref.lyricsEnabled) var lyricsOn = false
    @AppStorage(Pref.lyricsInNotch) var lyricsInNotch = true
    @AppStorage(Pref.lyricsTranslate) var lyricsTranslate = false
    @AppStorage(Pref.uiScale) var uiScale = 1.0
    @AppStorage(Pref.pillLines) var pillLines = 1
    @AppStorage(Pref.showArtwork) var showArtwork = true
    @AppStorage(Pref.showCalendar) var showCalendar = true
    @AppStorage(Pref.calDate) var calDate = true
    @AppStorage(Pref.calEvent) var calEvent = true
    @AppStorage(Pref.qbCaffeinate) var qbCaffeinate = true
    @AppStorage(Pref.qbTimer) var qbTimer = true
    @AppStorage(Pref.qbCapture) var qbCapture = true
    @AppStorage(Pref.qbColor) var qbColor = true
    @AppStorage(Pref.qbShortcuts) var qbShortcuts = true
    @AppStorage(Pref.captureMode) var captureMode = "area"
    @AppStorage(Pref.captureClipboard) var captureClipboard = true
    @AppStorage(Pref.bgStyle) var bgStyle = "black"
    @AppStorage(Pref.bgColor) var bgHex = "#1F2A44"
    @AppStorage(Pref.styleCollapsed) var styleCollapsed = false
    @AppStorage(Pref.glassDensity) var glassDensity = 0.35
    @AppStorage(Pref.glassClear) var glassClear = true
    @AppStorage(Pref.autoUpdateCheck) var autoUpdateCheck = true
    @AppStorage(Pref.autoUpdateInstall) var autoUpdateInstall = true
    @ObservedObject var updater = UpdateService.shared
    @AppStorage(Pref.closedIcon) var closedIcon = "equalizer"
    @AppStorage(Pref.closedIconIdle) var closedIconIdle = false
    @AppStorage(Pref.hudVolume) var hudVolume = true
    @AppStorage(Pref.hudBrightness) var hudBrightness = true
    @AppStorage(Pref.hudKeyboard) var hudKeyboard = true
    @AppStorage(Pref.hudBrightnessAuto) var hudBrightnessAuto = false
    @AppStorage(Pref.hudKeyboardAuto) var hudKeyboardAuto = false
    @AppStorage(Pref.trackpadSlide) var trackpadSlide = false
    @AppStorage(Pref.trackpadEdge) var trackpadEdge = "normal"
    @AppStorage(Pref.hudStyle) var hudStyle = "bar"
    @AppStorage(Pref.hudDuration) var hudDuration = 1.6
    @AppStorage(Pref.hudHideSystem) var hudHideSystem = false
    @AppStorage(Pref.hudStep) var hudStep = 6.0
    @AppStorage(Pref.hudFineKey) var hudFineKey = "shiftOption"
    @ObservedObject var hud = HUDService.shared
    @AppStorage(Pref.lowBatteryAlert) var lowBatteryAlert = true
    @AppStorage(Pref.lowBatteryDevices) var lowBatteryDevices = true
    @AppStorage(Pref.lowBatteryLevel) var lowBatteryLevel = 20.0
    @AppStorage(Pref.bluetoothBatteries) var bluetoothBatteries = true
    @AppStorage(Pref.headerDeviceBattery) var headerDeviceBattery = true
    @AppStorage(Pref.bannerBluetooth) var bannerBluetooth = true
    @AppStorage(Pref.privacyIndicator) var privacyIndicator = true
    @AppStorage(Pref.focusIndicator) var focusIndicator = false
    @AppStorage(Pref.downloadIndicator) var downloadIndicator = false
    @AppStorage(Pref.weatherEnabled) var weatherEnabled = false
    @ObservedObject var focusSvc = FocusService.shared
    @ObservedObject var weatherSvc = WeatherService.shared
    @State private var cityQuery = UserDefaults.standard.string(forKey: Pref.weatherCity) ?? ""
    @AppStorage(Pref.collapsedExtraW) var exW = 0.0
    @AppStorage(Pref.collapsedExtraH) var exH = 0.0
    // Seçici kendi hassas rengini tutar; hex yalnızca kayda yazılır (geri okunmaz) → sürüklerken renk kaymaz
    @State private var pickerColor = Color(hex: UserDefaults.standard.string(forKey: Pref.bgColor) ?? "#1F2A44")
    @State private var loginItem = LaunchAtLogin.enabled
    @State private var language = AppLanguage.current

    @ViewBuilder func sectionView(_ id: String) -> some View {
        switch id {
        case "look":
            Section("Görünüm") {
                HStack {
                    Text("Boyut")
                    Slider(value: $uiScale, in: 0.8...1.3, step: 0.05)
                    Text("\(Int((uiScale * 100).rounded()))%").monospacedDigit().frame(width: 50)
                    Button("Sıfırla") { uiScale = 1.0 }.disabled(uiScale == 1.0)
                }.srow("look/Boyut")
                Toggle("Albüm kapağını göster", isOn: $showArtwork).srow("look/Albüm kapağını göster")
                HStack {
                    Text("Kapalı notch genişliği")
                    Slider(value: $exW, in: -60...80, step: 2, onEditingChanged: { NotchController.shared.previewCollapsed(editing: $0) })
                    Text(exW == 0 ? "Varsayılan" : (exW > 0 ? "+\(Int(exW)) pt" : "−\(Int(-exW)) pt")).monospacedDigit().frame(width: 70)
                }.srow("look/Kapalı notch genişliği")
                HStack {
                    Text("Kapalı notch yüksekliği")
                    Slider(value: $exH, in: -14...24, step: 1, onEditingChanged: { NotchController.shared.previewCollapsed(editing: $0) })
                    Text(exH == 0 ? "Varsayılan" : (exH > 0 ? "+\(Int(exH)) pt" : "−\(Int(-exH)) pt")).monospacedDigit().frame(width: 70)
                }.srow("look/Kapalı notch yüksekliği")
                Text("Eksi değerler kapalı notch'u küçültür. Notch'lu Mac'lerde ortadaki kısım donanımdır, o küçülmez; küçülme yanlardaki kanatlarda ve notch'suz Mac'lerde görünür. Kaydırırken notch geçici olarak kapalı hâlde gösterilir.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Arka plan", selection: $bgStyle) {
                    Text("Siyah (notch ile bütünleşik)").tag("black")
                    Text("Düz renk").tag("color")
                    Text("Albüm rengi").tag("album")
                    if #available(macOS 26, *) { Text("Liquid Glass").tag("glass") }
                }.srow("look/Arka plan")
                if bgStyle == "glass" {
                    Picker("Cam tipi", selection: $glassClear) {
                        Text("Şeffaf (iOS Liquid Glass)").tag(true)
                        Text("Buzlu").tag(false)
                    }.pickerStyle(.segmented).srow("look/Cam tipi")
                    HStack {
                        Text("Cam yoğunluğu")
                        Slider(value: $glassDensity, in: 0...1, step: 0.05)
                        Text("\(Int(glassDensity * 100))%").monospacedDigit().frame(width: 50)
                    }.srow("look/Cam yoğunluğu")
                    Text("Yoğunluk arttıkça cam koyulaşır ve yazılar daha okunaklı olur. Düşük yoğunlukta arkadaki duvar kâğıdı daha çok görünür.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if bgStyle == "color" {
                    ColorPicker("Renk", selection: $pickerColor, supportsOpacity: false)
                        .onChange(of: pickerColor) { _, c in bgHex = c.hexString }
                }
                Toggle("Kapalıyken de uygula", isOn: $styleCollapsed).disabled(bgStyle == "black").srow("look/Kapalıyken de uygula")
                    .collapsesNotch()
                    .onChange(of: styleCollapsed) { _, _ in NotchController.shared.showCollapsedResult() }
                Text("Kapalıyken notch varsayılan olarak siyah kalır (donanım notch'uyla bütünleşir); bu seçenek açılırsa seçtiğin stil kapalı hâle de uygulanır. Fiziksel notch'un olduğu kısım her zaman siyah görünür.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "behavior":
            Section("Davranış") {
                Toggle("Üzerine gelince aç (kapalıysa tıkla)", isOn: $openOnHover).srow("behavior/Üzerine gelince aç (kapalıysa tıkla)")
                HStack { Text("Açılma gecikmesi"); Slider(value: $hoverDelay, in: 0...0.6); Text("\(Int(hoverDelay * 1000)) ms").monospacedDigit().frame(width: 60) }.srow("behavior/Açılma gecikmesi")
                HStack { Text("Kapanma gecikmesi"); Slider(value: $closeDelay, in: 0...1.5, step: 0.05); Text("\(Int(closeDelay * 1000)) ms").monospacedDigit().frame(width: 60) }.srow("behavior/Kapanma gecikmesi")
                HStack { Text("Açılma alanı"); Slider(value: $hotPadding, in: 0...80, step: 2, onEditingChanged: { NotchController.shared.hotPreview(editing: $0) }); Text(hotPadding == 0 ? "Notch" : "+\(Int(hotPadding)) pt").monospacedDigit().frame(width: 60) }.srow("behavior/Açılma alanı")
                Color.clear.frame(height: 0).onChange(of: hotPadding) { _, _ in NotchController.shared.hotPreview(editing: nil) }
                Text("Açılma alanı: fare notch'a bu kadar yaklaşınca açılır (yanlara ve aşağıya doğru genişler). Kapanma gecikmesi: fare notch'tan çıktıktan ne kadar sonra kapanacağı.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Canlı etkinlikler (müzik, zamanlayıcı, şarj)", isOn: $live).srow("behavior/Canlı etkinlikler (müzik, zamanlayıcı, şarj)")
                Toggle("Dokunsal geri bildirim", isOn: $haptics).srow("behavior/Dokunsal geri bildirim")
                Picker("Raf içeriği otomatik temizlensin", selection: $shelfExpire) {
                    Text("Hiçbir zaman").tag(0); Text("1 gün sonra").tag(1); Text("7 gün sonra").tag(7); Text("30 gün sonra").tag(30)
                }.srow("behavior/Raf içeriği otomatik temizlensin")
                Picker("Pano geçmişi kaç öğe tutsun", selection: $clipLimit) {
                    Text("10").tag(10); Text("30").tag(30); Text("50").tag(50); Text("100").tag(100)
                }.srow("behavior/Pano geçmişi kaç öğe tutsun")
                .onChange(of: clipLimit) { _, _ in ClipboardService.shared.prune() }
                Picker("Pano öğeleri otomatik silinsin", selection: $clipExpireHours) {
                    Text("Hiçbir zaman").tag(0); Text("1 saat sonra").tag(1); Text("1 gün sonra").tag(24); Text("7 gün sonra").tag(168)
                }.srow("behavior/Pano öğeleri otomatik silinsin")
                .onChange(of: clipExpireHours) { _, _ in ClipboardService.shared.prune() }
                Text("Sabitlenen pano öğeleri hiçbir zaman silinmez.").font(.caption).foregroundStyle(.secondary)
                Toggle("Girişte otomatik başlat", isOn: Binding(get: { loginItem }, set: { loginItem = $0; LaunchAtLogin.set($0) })).srow("behavior/Girişte otomatik başlat")
                Picker("Dil", selection: $language) {
                    Text("Otomatik (sistem)").tag("auto")
                    Text("Türkçe").tag("tr")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "Deutsch").tag("de")
                    Text(verbatim: "Español").tag("es")
                    Text(verbatim: "Français").tag("fr")
                    Text(verbatim: "Português (Brasil)").tag("pt-BR")
                }.srow("behavior/Dil")
                .onChange(of: language) { _, v in AppLanguage.apply(v) }
            }
        case "buddy":
            Section("Maskot") { BuddySettingsSection() }
        case "ai":
            Section("Yapay Zeka") { AISettingsSection() }
        case "care":
            Section("Bakım") {
                Button("İzinleri kontrol et…") { WizardWindow.show() }
                Button("Rehberi başlat…") { GuideService.shared.start() }
                Button("Özellik turu…") { TourWindow.show() }
                Button("Ayarları dışa aktar…") { SettingsBackup.export() }
                Button("Ayarları içe aktar…") { SettingsBackup.import() }
                Text("Tüm ayarlarını bir dosyaya kaydeder ya da bir dosyadan geri yükler. İçe aktarınca uygulama yeniden açılır.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Önbellek Temizleyiciyi aç…") { CleanerWindow.show() }
                Text("Gereksiz önbellek ve günlük dosyalarını neye ait olduklarıyla listeler; sen onaylamadan hiçbir şey silmez.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "updates":
            Section("Güncellemeler") {
                HStack {
                    Text("Sürüm \(updater.current)")
                    Spacer()
                    Text(updater.status).font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Güncellemeleri otomatik denetle", isOn: $autoUpdateCheck).srow("updates/Güncellemeleri otomatik denetle")
                Toggle("Yeni sürümü otomatik kur ve yeniden başlat", isOn: $autoUpdateInstall).disabled(!autoUpdateCheck).srow("updates/Yeni sürümü otomatik kur ve yeniden başlat")
                HStack {
                    Button("Şimdi denetle") { updater.check() }.disabled(updater.busy)
                    if updater.available != nil { Button("Şimdi kur") { updater.install() } }
                }
                Text("Sürümler GitHub'dan (Farukzbek/Mate-Notch) denetlenir. İndirilen paketin sağlama toplamı ve imzası doğrulanır. Kayıt sürerken veya notch açıkken kurulum beklenir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "closedicon":
            Section("Kapalı notch simgesi") {
                Picker("Müzik göstergesi", selection: $closedIcon) {
                    ForEach(ClosedIcon.allCases) { i in Label(i.title, systemImage: i.symbol).tag(i.rawValue) }
                }.srow("closedicon/Müzik göstergesi")
                .collapsesNotch()
                .onChange(of: closedIcon) { _, _ in NotchController.shared.showCollapsedResult() }
                Toggle("İçerik oynatılmıyorken de simgeyi göster", isOn: $closedIconIdle).srow("closedicon/İçerik oynatılmıyorken de simgeyi göster")
                    .disabled(closedIcon == "none")
                    .collapsesNotch()
                    .onChange(of: closedIconIdle) { _, _ in NotchController.shared.showCollapsedResult() }
                Text("Müzik çalarken notch'un sağında görünür; ses dalgası ve diğer simgeler çalarken hareket eder. Sözler açık ya da kapalı olsun gösterge her zaman görünür. Bu ayarlarla uğraşırken notch kapalı hâlde gösterilir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "hud":
            Section("Ses ve parlaklık göstergesi") {
                Toggle("Ses değişikliklerini notch'ta göster", isOn: $hudVolume).collapsesNotch().srow("hud/Ses değişikliklerini notch'ta göster")
                Toggle("Parlaklık değişikliklerini notch'ta göster", isOn: $hudBrightness).collapsesNotch().srow("hud/Parlaklık değişikliklerini notch'ta göster")
                Toggle("Otomatik parlaklık ayarında da göster", isOn: $hudBrightnessAuto).disabled(!hudBrightness).srow("hud/Otomatik parlaklık ayarında da göster")
                Toggle("Klavye aydınlatması değişikliklerini göster", isOn: $hudKeyboard).srow("hud/Klavye aydınlatması değişikliklerini göster")
                    .disabled(!hud.keyboardAvailable).collapsesNotch()
                Toggle("Klavye ışığı otomatik ayarlandığında da göster", isOn: $hudKeyboardAuto).disabled(!hud.keyboardAvailable || !hudKeyboard).srow("hud/Klavye ışığı otomatik ayarlandığında da göster")
                Toggle("Trackpad kenarından ses ve parlaklık", isOn: $trackpadSlide).srow("hud/Trackpad kenarından ses ve parlaklık")
                    .onChange(of: trackpadSlide) { _, _ in TrackpadSlide.shared.apply() }
                if trackpadSlide {
                    Picker("Trackpad kenar genişliği", selection: $trackpadEdge) {
                        Text("Dar").tag("narrow")
                        Text("Normal").tag("normal")
                        Text("Geniş").tag("wide")
                    }.srow("hud/Trackpad kenar genişliği")
                    .onChange(of: trackpadEdge) { _, _ in TrackpadSlide.shared.apply() }
                }
                Text("İki parmağını trackpad'in sağ kenarında yukarı/aşağı kaydırınca ses, sol kenarında parlaklık %1'lik adımlarla değişir. O sırada sayfanın kaymaması için Erişilebilirlik izni gerekir.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Gösterge stili", selection: $hudStyle) {
                    Text("Çubuk + yüzde").tag("bar")
                    Text("Yalnızca çubuk").tag("barOnly")
                    Text("Yalnızca yüzde").tag("percent")
                    Text("Yalnızca simge").tag("icon")
                }.srow("hud/Gösterge stili")
                .collapsesNotch()
                .onChange(of: hudStyle) { _, _ in NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.volume) }
                Picker("Gösterge boyutu", selection: $hudSize) {
                    Text("Küçük").tag("small"); Text("Normal").tag("normal"); Text("Büyük").tag("large")
                }.srow("hud/Gösterge boyutu")
                .collapsesNotch()
                .onChange(of: hudSize) { _, _ in NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.volume) }
                Picker("Gösterge rengi", selection: $hudTint) {
                    Text("Beyaz").tag("white"); Text("Mavi").tag("blue"); Text("Yeşil").tag("green")
                    Text("Turuncu").tag("orange"); Text("Pembe").tag("pink")
                }.srow("hud/Gösterge rengi")
                .collapsesNotch()
                .onChange(of: hudTint) { _, _ in NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.volume) }
                HeadphoneIconRow().srow("hud/Kulaklık simgesi")
                HStack {
                    Text("Gösterge süresi")
                    Slider(value: $hudDuration, in: 0.8...4, step: 0.1)
                    Text(String(format: "%.1f sn", hudDuration)).monospacedDigit().frame(width: 50)
                }.collapsesNotch().srow("hud/Gösterge süresi")
                HStack {
                    Text("Önizle")
                    Button("Ses") { NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.volume) }
                    Button("Parlaklık") { NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.brightness) }
                    if hud.keyboardAvailable { Button("Klavye") { NotchController.shared.showCollapsedResult(); HUDService.shared.preview(.keyboard) } }
                }
                Toggle("Tuşları Mate Notch işlesin: sistem göstergesi gizlenir, adım ayarlanır (deneysel)", isOn: $hudHideSystem).srow("hud/Tuşları Mate Notch işlesin: sistem göstergesi gizlenir, adım ayarlanır (deneysel)")
                    .onChange(of: hudHideSystem) { _, _ in HUDService.shared.applyHideSystem(userInitiated: true) }
                HStack {
                    Text("Tuş başına değişim")
                    Slider(value: $hudStep, in: 1...20, step: 1)
                    Text("%\(Int(hudStep))").monospacedDigit().frame(width: 40)
                }.srow("hud/Tuş başına değişim")
                .disabled(!hudHideSystem).opacity(hudHideSystem ? 1 : 0.5)
                Picker("İnce adım tuşu", selection: $hudFineKey) {
                    Text("⇧⌥ (Shift + Option)").tag("shiftOption")
                    Text("⌥ (Option)").tag("option")
                    Text("⇧ (Shift)").tag("shift")
                    Text("⌃ (Control)").tag("control")
                }.srow("hud/İnce adım tuşu")
                .disabled(!hudHideSystem).opacity(hudHideSystem ? 1 : 0.5)
                if !hudHideSystem {
                    Text("Ses açma/kısma ve parlaklık açma/kısma tuşlarının her basışta kaç yüzde değişeceği. Bu ayar yalnızca yukarıdaki seçenek açıkken geçerli (tuşları Mate Notch işlediği için).")
                        .font(.caption).foregroundStyle(.orange)
                }
                if hudHideSystem && hud.axWaiting {
                    Button("Erişilebilirlik ayarlarını aç") { NSWorkspace.shared.open(HUDService.accessibilityURL) }
                }
                if !hud.hideStatus.isEmpty { Text(hud.hideStatus).font(.caption).foregroundStyle(hudHideSystem ? .green : .orange) }
                Text("Bu seçenek açıkken ses, parlaklık ve klavye ışığı tuşlarını Mate Notch işler: macOS'un ekran ortasındaki karesi çıkmaz, ses/parlaklık adımı yukarıdaki yüzdeyle değişir (ince adım tuşuyla dörtte biri). Klavye ışığı macOS'un kendi adımında (≈%6) kalır. Klavye ışığının boşta kalınca kendiliğinden kısılması/geri açılması için gösterge çıkmaz. Erişilebilirlik izni ister. Kapatınca tuşlar normale döner. Parlaklık ve klavye ışığı için macOS'un özel arayüzleri kullanılır; yerleşik ekranlarda çalışır.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "battery":
            Section("Pil ve düşük pil uyarısı") {
                Toggle("Düşük pil uyarısı (Mac)", isOn: $lowBatteryAlert).srow("battery/Düşük pil uyarısı (Mac)")
                Toggle("Bluetooth cihazlar için de uyar (kulaklık, fare…)", isOn: $lowBatteryDevices).disabled(!bluetoothBatteries).srow("battery/Bluetooth cihazlar için de uyar (kulaklık, fare…)")
                HStack {
                    Text("Uyarı seviyesi")
                    Slider(value: $lowBatteryLevel, in: 5...50, step: 5)
                    Text("%\(Int(lowBatteryLevel))").monospacedDigit().frame(width: 40)
                }.srow("battery/Uyarı seviyesi")
                Toggle("Bluetooth cihaz pillerini oku", isOn: $bluetoothBatteries).srow("battery/Bluetooth cihaz pillerini oku")
                    .onChange(of: bluetoothBatteries) { _, _ in DeviceBatteryService.shared.refresh() }
                Toggle("Pil simgesinin üstüne gelince bağlı cihazların pilini göster", isOn: $headerDeviceBattery).srow("battery/Pil simgesinin üstüne gelince bağlı cihazların pilini göster")
                Text("Pil yüzdesine tıklayınca Piller ekranı açılır. Uyarı iki aşamalıdır: seçtiğin seviyede \"Pil azalıyor\", yaklaşık %10'da \"Pil çok düşük\" (Mac için ses de çalar); şarja takılınca ya da seviye yükselince sıfırlanır. Bazı kulaklıklar (ör. bazı yarı kablosuz modeller) pil seviyesini macOS'a bildirmez; onlar için yüzde gösterilemez. iPhone, iPad ve Apple Watch pilleri macOS tarafından üçüncü taraf uygulamalara verilmiyor.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "alerts":
            Section("Göstergeler ve bildirimler") {
                Toggle("Bluetooth kulaklık bağlanınca bildir (AirPods pil durumu dahil)", isOn: $bannerBluetooth).srow("alerts/Bluetooth kulaklık bağlanınca bildir (AirPods pil durumu dahil)")
                Toggle("Kamera / mikrofon kullanımdayken göster", isOn: $privacyIndicator).collapsesNotch().srow("alerts/Kamera / mikrofon kullanımdayken göster")
                Toggle("İndirme ilerlemesini göster (İndirilenler klasörü)", isOn: $downloadIndicator).collapsesNotch().srow("alerts/İndirme ilerlemesini göster (İndirilenler klasörü)")
                Text("Kamera/mikrofon göstergesi izin gerektirmez. İndirilenler için macOS bir kez izin sorar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "focus":
            Section("Odak (Rahatsız Etmeyin)") {
                Toggle("Odak açıkken notch'ta ay simgesi göster", isOn: $focusIndicator).collapsesNotch().srow("focus/Odak açıkken notch'ta ay simgesi göster")
                    .onChange(of: focusIndicator) { _, on in if on { FocusService.shared.enable() } else { FocusService.shared.refresh() } }
                if focusIndicator {
                    HStack(spacing: 8) {
                        Circle().fill(focusSvc.authorized ? Color.green : Color.orange).frame(width: 8, height: 8)
                        Text(focusSvc.status.isEmpty ? L("İzin bekleniyor…") : focusSvc.status).font(.callout)
                        Spacer()
                        if focusSvc.authorized { Text(focusSvc.active ? "Şu an: Açık" : "Şu an: Kapalı").foregroundStyle(.secondary).font(.callout) }
                    }
                    if focusSvc.needsSettings {
                        Button("Odak izin ayarlarını aç") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Focus")!) }
                    } else if !focusSvc.authorized {
                        Button("İzin ver") { FocusService.shared.enable() }
                    }
                }
                Text("Mac'inde bir Odak (Rahatsız Etmeyin, Çalışma, Uyku…) açılınca notch'un yanında ay simgesi çıkar, maskot sakinleşir. macOS bir kez izin sorar; yalnızca Odak'ın açık olup olmadığı okunur, hangi Odak olduğu değil.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "weather":
            Section("Hava durumu") {
                Toggle("Hava durumunu göster (Ana Sayfa)", isOn: $weatherEnabled).srow("weather/Hava durumunu göster (Ana Sayfa)")
                    .onChange(of: weatherEnabled) { _, _ in WeatherService.shared.refresh() }
                if weatherEnabled {
                    Picker("Sıcaklık birimi", selection: $weatherUnit) { Text("°C").tag("c"); Text("°F").tag("f") }.srow("weather/Sıcaklık birimi")
                        .pickerStyle(.segmented)
                    HStack {
                        TextField("Şehir (ör. İstanbul)", text: $cityQuery).onSubmit { WeatherService.shared.search(cityQuery) }
                        Button("Ara") { WeatherService.shared.search(cityQuery) }
                    }
                    if !weatherCity.isEmpty {
                        HStack {
                            Label(weatherCity, systemImage: "mappin.and.ellipse")
                            Spacer()
                            if let t = weatherSvc.temp {
                                Image(systemName: weatherSvc.symbol).symbolRenderingMode(.multicolor)
                                Text("\(weatherUnit == "f" ? Int((Double(t) * 9 / 5 + 32).rounded()) : t)°").monospacedDigit().bold()
                            }
                            Button("Yenile") { WeatherService.shared.refresh() }.buttonStyle(.borderless)
                        }
                    }
                    if !weatherSvc.searchStatus.isEmpty { Text(weatherSvc.searchStatus).font(.caption).foregroundStyle(.secondary) }
                }
                Text("Hava durumu Open-Meteo'dan gelir (anahtar gerekmez); yalnızca seçtiğin şehrin adı/konumu gönderilir, Mac'inin konumu kullanılmaz.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "home":
            Section("Ana Sayfa") {
                Toggle("Takvim kartı", isOn: $showCalendar).srow("home/Takvim kartı")
                Toggle("Bugünün tarihini göster", isOn: $calDate).disabled(!showCalendar).srow("home/Bugünün tarihini göster")
                Toggle("Sıradaki etkinliği göster", isOn: $calEvent).disabled(!showCalendar).srow("home/Sıradaki etkinliği göster")
                Toggle("Bağlantılı toplantıdan 5 dk önce uyar (Katıl düğmesi her zaman görünür)", isOn: $meetingAlert).srow("home/Bağlantılı toplantıdan 5 dk önce uyar (Katıl düğmesi her zaman görünür)")
                Toggle("Uyanık tut düğmesi", isOn: $qbCaffeinate).srow("home/Uyanık tut düğmesi")
                Toggle("25 dk odak düğmesi", isOn: $qbTimer).srow("home/25 dk odak düğmesi")
                Toggle("Ekran görüntüsü düğmesi", isOn: $qbCapture).srow("home/Ekran görüntüsü düğmesi")
                Toggle("Renk seçici düğmesi (ekrandan renk al, hex kodunu kopyala)", isOn: $qbColor).srow("home/Renk seçici düğmesi (ekrandan renk al, hex kodunu kopyala)")
                Toggle("Kısayollar düğmesi (Apple Kısayollar'ı çalıştır)", isOn: $qbShortcuts).srow("home/Kısayollar düğmesi (Apple Kısayollar'ı çalıştır)")
            }
        case "capture":
            Section("Ekran görüntüsü butonu") {
                Picker("Buton ne yapsın", selection: $captureMode) {
                    Text("Seçilen alanın görüntüsü").tag("area")
                    Text("Tam ekran görüntüsü").tag("full")
                    Text("Video kaydı (tekrar basınca durur)").tag("video")
                    Text("Sistem çekim aracı (⇧⌘5)").tag("tool")
                }.srow("capture/Buton ne yapsın")
                Toggle("Görüntüyü panoya kopyala (kapalıysa Masaüstü'ne kaydet)", isOn: $captureClipboard).srow("capture/Görüntüyü panoya kopyala (kapalıysa Masaüstü'ne kaydet)")
                    .disabled(captureMode == "video" || captureMode == "tool")
                Text("Video kayıtları her zaman Masaüstü'ne .mov olarak kaydedilir. Kayıt sırasında notch'ta kırmızı \"KAYIT\" görünür. İlk kullanımda macOS Ekran Kaydı izni isteyebilir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "lyrics":
            Section("Mate Lyrics") {
                Toggle("Şarkı sözlerini göster", isOn: $lyricsOn).srow("lyrics/Şarkı sözlerini göster")
                Toggle("Notch'ta anlık söz satırı", isOn: $lyricsInNotch).disabled(!lyricsOn).srow("lyrics/Notch'ta anlık söz satırı")
                    .collapsesNotch()
                    .onChange(of: lyricsInNotch) { _, _ in NotchController.shared.showCollapsedResult() }
                Toggle("Sözleri arayüz diline çevir (yapay zeka)", isOn: $lyricsTranslate).disabled(!lyricsOn).srow("lyrics/Sözleri arayüz diline çevir (yapay zeka)")
                    .onChange(of: lyricsTranslate) { _, _ in LyricsService.shared.translateIfNeeded() }
                Text("Şarkının sözleri bir kez, cihaz içi Apple modeliyle (ya da bağladığın bulut modelle) çevrilir; çeviri açıkken özgün söz yerine gösterilir. Bulut model bağlıysa sözler o sağlayıcıya gönderilir. Sağ tık menüsünden de açılıp kapanır.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Notch'ta kaç satır görünsün", selection: $pillLines) {
                    Text("1 satır").tag(1)
                    Text("2 satır (anlık + sonraki)").tag(2)
                }.srow("lyrics/Notch'ta kaç satır görünsün")
                .pickerStyle(.segmented).disabled(!lyricsOn || !lyricsInNotch)
                .collapsesNotch()
                .onChange(of: pillLines) { _, _ in NotchController.shared.showCollapsedResult() }
                Text("Söz satırı Ana Sayfa'da şarkı adının altında görünür; oradaki 💬 düğmesiyle de açıp kapatabilirsin. Sözler lrclib.net'ten gelir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "tabs":
            Section("Sekmeler") {
                Toggle("Raf", isOn: $showShelf).srow("tabs/Raf")
                Toggle("Pano geçmişi", isOn: $showClipboard).srow("tabs/Pano geçmişi")
                Toggle("Zamanlayıcı", isOn: $showTimer).srow("tabs/Zamanlayıcı")
                Toggle("Sistem durumu", isOn: $showStats).srow("tabs/Sistem durumu")
                Toggle("Yapay zeka sekmesi ve düğmesi", isOn: $showAI).srow("tabs/Yapay zeka sekmesi ve düğmesi")
                Toggle("Notlar", isOn: $showNotes).srow("tabs/Notlar")
                Toggle("Ses mikseri", isOn: $showMixer).srow("tabs/Ses mikseri")
                if showMixer {
                    Button("Mikser seviyelerini sıfırla") { MixerService.shared.resetAll() }
                    Text("Her uygulama için ayarladığın ses seviyesi hatırlanır; bu düğme hepsini %100'e döndürür.").font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Kamera aynası", isOn: $showMirror).srow("tabs/Kamera aynası")
                Toggle("Kestirmeler sekmesi", isOn: $showShortcutsTab).srow("tabs/Kestirmeler sekmesi")
                Toggle("Nowlight ışıkları", isOn: $showNowlight).srow("tabs/Nowlight ışıkları")
                if showNowlight { NowlightSettingsRows() }
                Picker("Ağ hızı birimi", selection: $netUnit) {
                    Text("Mbps (bit, hız testleriyle aynı)").tag("bits")
                    Text("MB/s (bayt)").tag("bytes")
                }.srow("tabs/Ağ hızı birimi")
            }
        case "clocks":
            Section("Dünya saati") {
                ForEach(0..<3, id: \.self) { i in
                    Picker(L("Saat \(i + 1)"), selection: i == 0 ? $clock1 : (i == 1 ? $clock2 : $clock3)) {
                        Text("Yok").tag("")
                        ForEach(WorldClock.cities, id: \.id) { Text($0.name).tag($0.id) }
                    }
                }
                Text("Seçtiğin şehirlerin saati Sistem sekmesinin altında görünür; yanında senin saatinle farkı yazar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case "shortcut":
            Section("Kısayol") {
                ForEach(HotKeyAction.allCases) { a in
                    HStack { Text(a.title); Spacer(); ShortcutRecorder(action: a) }
                }
                Text("Bir kutuya tıkla, sonra kısayola bas (⌃, ⌥ ya da ⌘ ile birlikte). Esc iptal eder, Sil temizler. Sekme kısayolu o sekmeyi açar; zaten açıksa notch'u kapatır.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        default: EmptyView()
        }
    }

    var body: some View {
        SettingsShell { AnyView(sectionView($0)) }
    }
}


// MARK: - Mate Lyrics entegrasyonu

struct LyricPill: View {
    @ObservedObject var lyrics = LyricsService.shared
    @ObservedObject var media = MediaService.shared
    @AppStorage(Pref.pillLines) var pillLines = 1

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let lines: [LyricLine] = { if case .synced(let l) = lyrics.state { return l } else { return [] } }()
            let idx = lyrics.index(in: lines, at: media.position) ?? -1
            VStack(spacing: 2) {
                ForEach(0..<(pillLines >= 2 ? 2 : 1), id: \.self) { o in
                    let i = idx + o
                    let valid = lines.indices.contains(i)
                    let raw = valid ? lyrics.shown(lines[i]) : " "
                    let text = raw == "♪" ? "♪  ♪  ♪" : raw
                    Text(text)
                        .font(.system(size: o == 0 ? 12.5 : 11, weight: o == 0 ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(o == 0 ? (raw == "♪" ? 0.45 : 0.95) : 0.38))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 22)
                        .frame(maxWidth: .infinity)
                        .id(valid ? lines[i].id : -1000 - i)
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                removal: .move(edge: .top).combined(with: .opacity)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: idx)
        }
    }
}

/// Ana sayfadaki müzik kartında şarkı adının altındaki tek satır söz.
struct CardLyric: View {
    @ObservedObject var lyrics = LyricsService.shared
    @ObservedObject var media = MediaService.shared
    @AppStorage(Pref.lyricsEnabled) var on = false
    private var browse: Int { get { lyrics.browse } nonmutating set { lyrics.browse = newValue } }   // kaydırarak gezinme (MediaCard'daki "eşzamanla" düğmesi de bunu okur)
    @State private var lastBrowse = Date.distantPast
    @State private var hoverRow: Int?
    @State private var plainTop = 0               // senkronsuz sözlerde ilk görünen satır

    /// Yalnızca sözü olan (senkron) veya enstrümantal şarkılarda göster; "söz yok" yazısı yok, alan hiç açılmaz.
    var visible: Bool {
        guard on else { return false }
        switch lyrics.state {
        case .synced, .instrumental: return true
        case .plain(let rows): return rows.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        default: return false
        }
    }

    var body: some View {
        Group {
            if visible { block.transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading))) }
        }
        .animation(.smooth(duration: 0.4), value: visible)
        .onChange(of: lyrics.state) { _, _ in browse = 0; plainTop = 0 }
        // Kaydırılan sözler kendiliğinden geri dönmez: yalnızca "Sözleri eşzamanla" düğmesi (ya da bir satıra tıklamak) döndürür.
        // Notch kapanınca eski kaydırma unutulur, yeniden açılışta sözler çalan satırdan başlar.
        .onReceive(NotchState.shared.$isOpen) { open in if !open { browse = 0 } }
    }

    var block: some View {
        Group {
            switch lyrics.state {
            case .synced(let lines): syncedBlock(lines)
            case .plain(let rows): plainBlock(rows)
            default: dim(L("Enstrümantal"))
            }
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .leading)
        .clipped()
    }

    func syncedBlock(_ lines: [LyricLine]) -> some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let idx = lyrics.index(in: lines, at: media.position) ?? -1
            let center = idx + browse
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach([-1, 0, 1], id: \.self) { o in
                        slot(lines, center + o, current: center + o == idx, browsing: browse != 0 && o == 0)
                            .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(hoverRow == o + 1 ? 0.10 : 0)))
                    }
                }
                .overlay(LyricInteraction(
                    onScroll: { scroll($0, lines) },
                    onClick: { click($0, lines) },
                    onHover: { hoverRow = $0 },
                    menu: { menu($0, lines) }))
                if lines.count > 1 {
                    let last = CGFloat(lines.count - 1)
                    LyricRail(position: CGFloat(max(0, center)) / last,
                              visible: 3 / CGFloat(lines.count),
                              playing: browse != 0 ? CGFloat(max(0, idx)) / last : nil)
                }
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: center)
        }
    }

    /// Senkronu olmayan sözler: yalnızca AÇIK notch'ta, durağan metin olarak (kaydırılabilir). Kapalı notch'ta gösterilmez.
    func plainBlock(_ rows: [String]) -> some View {
        let lines = rows.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let text = VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<3, id: \.self) { o in
                let i = plainTop + o
                Text(lines.indices.contains(i) ? lines[i] : " ")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(hoverRow == o ? 0.10 : 0)))
            }
        }
        .overlay(LyricInteraction(
            onScroll: { plainTop = min(max(plainTop + $0, 0), max(0, lines.count - 3)) },
            onClick: { _ in },
            onHover: { hoverRow = $0 },
            menu: { row in
                let m = NSMenu()
                let i = plainTop + row
                if lines.indices.contains(i) {
                    let t = lines[i]
                    m.addItem(ActionItem(L("Bu satırı Türkçeye çevir")) { AIState.shared.start(.toTR, text: t) })
                    m.addItem(ActionItem(L("Bu satırı açıkla")) { AIState.shared.start(.explain, text: t) })
                }
                let info = NSMenuItem(title: L("Senkronsuz söz (zamanlaması yok)"), action: nil, keyEquivalent: ""); info.isEnabled = false
                m.addItem(info)
                return m
            }))
        return HStack(spacing: 6) {
            text
            if lines.count > 3 {
                LyricRail(position: CGFloat(plainTop) / CGFloat(lines.count - 3), visible: 3 / CGFloat(lines.count))
                    .animation(.snappy(duration: 0.25), value: plainTop)
            }
        }
    }

    private func currentIndex(_ lines: [LyricLine]) -> Int { lyrics.index(in: lines, at: media.position) ?? -1 }

    /// Yukarı/aşağı kaydırma: satırlar arasında gezin (çalan satır değişmez, müzik kesilmez).
    private func scroll(_ d: Int, _ lines: [LyricLine]) {
        let idx = currentIndex(lines)
        let target = min(max(idx + browse + d, 0), lines.count - 1)
        browse = target - idx
        lastBrowse = Date()
    }

    /// Satıra tıkla: şarkıyı o satırın zamanına sar.
    private func click(_ row: Int, _ lines: [LyricLine]) {
        let i = currentIndex(lines) + browse + (row - 1)
        guard lines.indices.contains(i) else { return }
        media.seek(to: max(0, lines[i].time - lyrics.offset))
        withAnimation(.snappy) { browse = 0 }
    }

    private func menu(_ row: Int, _ lines: [LyricLine]) -> NSMenu {
        let m = NSMenu()
        let i = currentIndex(lines) + browse + (row - 1)
        if lines.indices.contains(i), lines[i].text != "♪" {
            let t = lines[i].text
            m.addItem(ActionItem(L("Bu satırı Türkçeye çevir")) { AIState.shared.start(.toTR, text: t) })
            m.addItem(ActionItem(L("Bu satırı açıkla")) { AIState.shared.start(.explain, text: t) })
            m.addItem(.separator())
        }
        m.addItem(ActionItem(UserDefaults.standard.bool(forKey: Pref.lyricsTranslate) ? L("Özgün sözleri göster") : L("Sözleri çevir")) {
            UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: Pref.lyricsTranslate), forKey: Pref.lyricsTranslate)
        })
        m.addItem(ActionItem(L("Sözleri öne al (+0,25 sn)")) { lyrics.adjust(by: 0.25) })
        m.addItem(ActionItem(L("Sözleri geciktir (−0,25 sn)")) { lyrics.adjust(by: -0.25) })
        let info = NSMenuItem(title: String(format: L("Senkron farkı: %+.2f sn"), lyrics.offset), action: nil, keyEquivalent: "")
        info.isEnabled = false
        m.addItem(info)
        return m
    }

    /// Çalan satır parlak; gezinirken seçili satır biraz parlar; diğerleri sönük.
    func slot(_ lines: [LyricLine], _ i: Int, current: Bool, browsing: Bool) -> some View {
        let valid = lines.indices.contains(i)
        let raw = valid ? lyrics.shown(lines[i]) : " "
        let text = raw == "♪" ? "♪  ♪  ♪" : raw
        return Text(text)
            .font(.system(size: current ? 13.5 : 11.5, weight: current ? .bold : .medium, design: .rounded))
            .foregroundStyle(.white.opacity(current ? 1 : (browsing ? 0.66 : 0.32)))
            .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16, alignment: .leading)
            .id(valid ? lines[i].id : -1000 - i)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .move(edge: .top).combined(with: .opacity)))
    }

    func dim(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.4))
    }
}

/// Sözlerin sağındaki ince dikey konum çizgisi: parlak parça görünen satırların şarkı sözleri içindeki yerini gösterir.
/// Elle gezinirken parça maviye döner, çalan satırın yeri de beyaz bir işaretle kalır.
struct LyricRail: View {
    var position: CGFloat                  // 0 (ilk satır) … 1 (son satır)
    var visible: CGFloat                   // görünen satırların toplama oranı (parçanın boyu)
    var playing: CGFloat? = nil            // yalnızca gezinirken: çalan satırın yeri

    private let height: CGFloat = 44
    private func clamp(_ v: CGFloat) -> CGFloat { min(1, max(0, v)) }

    var body: some View {
        let thumb = max(9, height * min(1, visible))
        Capsule().fill(.white.opacity(0.16))
            .frame(width: 3, height: height)
            .overlay(alignment: .top) {
                Capsule()
                    .fill(playing == nil ? Color.white.opacity(0.75) : Color(red: 0.55, green: 0.8, blue: 1))
                    .frame(width: 3, height: thumb)
                    .offset(y: (height - thumb) * clamp(position))
            }
            .overlay(alignment: .top) {
                if let playing {
                    Capsule().fill(.white).frame(width: 7, height: 2)
                        .offset(y: (height - thumb) * clamp(playing) + thumb / 2 - 1)
                }
            }
            .frame(width: 7)                       // işaret kırpılmasın
            .allowsHitTesting(false)
    }
}

/// Şarkı değişince kapak geçişi: `flip` kendi ekseninde dönerek (kapalı notch), `dim` kararıp yenisiyle açılarak (açık notch).
struct SwapArtwork: View {
    enum Style { case flip, dim }
    let image: NSImage?
    let side: CGFloat
    let radius: CGFloat
    let style: Style
    let noteSize: CGFloat

    @State private var shown: NSImage?
    @State private var started = false
    @State private var angle = 0.0
    @State private var dark = 0.0

    var body: some View {
        Group {
            if let a = started ? shown : image {
                Image(nsImage: a).resizable().scaledToFill()
            } else {
                ZStack { Color.white.opacity(0.1); Image(systemName: "music.note").font(.system(size: noteSize)) }
            }
        }
        .frame(width: side, height: side)
        .overlay(Color.black.opacity(dark))
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .task(id: image.map { ObjectIdentifier($0) }) { await swap() }
    }

    @MainActor private func swap() async {
        guard started else { shown = image; started = true; return }     // ilk görünüşte canlandırma yok
        guard shown !== image else {                                     // yarıda kalan geçişi toparla
            withAnimation(.easeOut(duration: 0.2)) { angle = 0; dark = 0 }
            return
        }
        let out = style == .flip ? 0.22 : 0.28
        withAnimation(.easeIn(duration: out)) { if style == .flip { angle = 90 } else { dark = 1 } }
        do { try await Task.sleep(nanoseconds: UInt64(out * 1_000_000_000)) } catch { return }
        shown = image
        if style == .flip {
            angle = -90
            do { try await Task.sleep(nanoseconds: 20_000_000) } catch { return }
        }
        withAnimation(.easeOut(duration: style == .flip ? 0.28 : 0.42)) { angle = 0; dark = 0 }
    }
}

/// Menü öğesi + kapanış (blok).
final class ActionItem: NSMenuItem {
    private let block: () -> Void
    init(_ title: String, _ block: @escaping () -> Void) {
        self.block = block
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { block() }
}

/// Söz bloğunun üstündeki görünmez katman: dikey kaydırma, satıra tıklama, üzerine gelme ve sağ tık menüsü.
/// (Üstteki SwiftUI düğmeleri/jestleri bu olayları almaz; o yüzden tek bir AppKit katmanı hepsini karşılar.)
struct LyricInteraction: NSViewRepresentable {
    var onScroll: (Int) -> Void           // +1: sonraki satıra, −1: öncekine
    var onClick: (Int) -> Void            // satır sırası 0...2
    var onHover: (Int?) -> Void
    var menu: (Int) -> NSMenu
    func makeNSView(context: Context) -> LyricInteractionView { let v = LyricInteractionView(); apply(v); return v }
    func updateNSView(_ v: LyricInteractionView, context: Context) { apply(v) }
    private func apply(_ v: LyricInteractionView) { v.onScroll = onScroll; v.onClick = onClick; v.onHover = onHover; v.menuProvider = menu }
}

final class LyricInteractionView: NSView {
    var onScroll: ((Int) -> Void)?
    var onClick: ((Int) -> Void)?
    var onHover: ((Int?) -> Void)?
    var menuProvider: ((Int) -> NSMenu)?
    private var accum: CGFloat = 0
    private let rowHeight: CGFloat = 16

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Satır, görünümün gerçek yüksekliğine göre bulunur (3 eşit satır): alttaki satır da üsttekiler gibi vurgulanır/tıklanır.
    private func row(_ e: NSEvent) -> Int {
        let h = bounds.height > 1 ? bounds.height : rowHeight * 3
        return min(2, max(0, Int(convert(e.locationInWindow, from: nil).y / (h / 3))))
    }

    override func scrollWheel(with e: NSEvent) {
        guard abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) else { super.scrollWheel(with: e); return }
        // Parmak yukarı = sonraki satırlar (içerik parmakla birlikte kayar)
        accum += -(e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * 12)
        let step: CGFloat = 14
        while accum >= step { onScroll?(1); accum -= step }
        while accum <= -step { onScroll?(-1); accum += step }
        if e.phase == .ended || e.phase == .cancelled { accum = 0 }
    }
    override func mouseDown(with e: NSEvent) { onClick?(row(e)) }
    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?(row(event)) }
    override func mouseMoved(with e: NSEvent) { onHover?(row(e)) }
    override func mouseExited(with e: NSEvent) { onHover?(nil) }

    // Fare konumu doğrudan okunur: izleme alanı/hit-test'e bağlı kalmadan her satır (alttaki dahil) vurgulanır.
    private var poll: Timer?
    private var lastRow: Int??
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        poll?.invalidate(); poll = nil
        guard window != nil else { return }
        poll = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.pollMouse() }
    }
    private func pollMouse() {
        guard let w = window, w.isVisible else { return }
        let p = convert(w.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        var r: Int? = nil
        if p.x >= 0, p.x <= bounds.width, p.y >= 0, p.y <= bounds.height {
            let h = bounds.height > 1 ? bounds.height : rowHeight * 3
            r = min(2, max(0, Int(p.y / (h / 3))))
        }
        if lastRow == nil || lastRow! != r { lastRow = .some(r); onHover?(r) }
    }
    deinit { poll?.invalidate() }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }
}

/// Sözleri Ana Sayfa'dan aç/kapat.
/// Sözler elle kaydırıldığında çıkan "Sözleri eşzamanla" düğmesi; yalnızca eşzamanlı (zaman damgalı) sözlerde, çalan satıra döner.
struct ResyncButton: View {
    @ObservedObject var lyrics = LyricsService.shared

    private var shown: Bool { if lyrics.browse != 0, case .synced = lyrics.state { return true } else { return false } }

    var body: some View {
        if shown {
            Button { withAnimation(.snappy) { lyrics.browse = 0 } } label: {
                Label("Sözleri eşzamanla", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 9.5, weight: .semibold)).lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).frame(height: 18)
                    .background(Capsule().fill(Color(red: 0.4, green: 0.65, blue: 1).opacity(0.28)))
                    .foregroundStyle(Color(red: 0.62, green: 0.8, blue: 1))
            }
            .buttonStyle(PressStyle())
            .transition(.scale(scale: 0.8, anchor: .trailing).combined(with: .opacity))
        }
    }
}

/// Söz eşzamanlama ayarı: müzik kartında, notch'un içinde. − sözleri geciktirir, + öne alır (0,25 sn adım); ortadaki değere tıklayınca sıfırlanır.
struct SyncAdjust: View {
    var width: CGFloat? = nil          // verilirse kapsül bu genişliğe yayılır (albüm kapağı kadar)
    @ObservedObject var lyrics = LyricsService.shared
    @AppStorage(Pref.lyricsEnabled) var on = false

    // Şarkı değişirken (sözler yüklenirken) kapsül yerinde kalır; yeni şarkıda eşzamanlı söz yoksa yavaşça kaybolur
    private var shown: Bool { on && lyrics.keepSyncControls }

    var body: some View {
        Group { capsule }.animation(.easeInOut(duration: 0.7), value: shown)
    }

    @ViewBuilder private var capsule: some View {
        if shown {
            HStack(spacing: 0) {
                Button { lyrics.adjust(by: -0.25) } label: { Image(systemName: "minus").frame(width: width == nil ? 16 : nil, height: width == nil ? 18 : 24).frame(maxWidth: width == nil ? nil : .infinity).contentShape(Rectangle()) }
                    .tip("−0,25 sn", .top, leading: width != nil)
                Button { lyrics.resetOffset() } label: {
                    Text(lyrics.offset == 0 ? "0.0s" : String(format: "%+.2fs", lyrics.offset))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(lyrics.offset == 0 ? .white.opacity(0.45) : Color(red: 0.55, green: 0.8, blue: 1))
                        .frame(minWidth: 34, minHeight: width == nil ? 18 : 24)
                }
                .tip(lyrics.offset == 0 ? L("Söz eşzamanlaması") : L("Sıfırla"), .top)
                Button { lyrics.adjust(by: 0.25) } label: { Image(systemName: "plus").frame(width: width == nil ? 16 : nil, height: width == nil ? 18 : 24).frame(maxWidth: width == nil ? nil : .infinity).contentShape(Rectangle()) }
                    .tip("+0,25 sn", .top)
            }
            .buttonStyle(PressStyle())
            .font(.system(size: width == nil ? 9 : 11, weight: .bold))
            .frame(width: width)
            .background(Capsule().fill(.white.opacity(0.10)))
            .transition(.opacity)
        }
    }
}

struct LyricsToggle: View {
    @AppStorage(Pref.lyricsEnabled) var on = false
    var body: some View {
        Button { withAnimation(.smooth(duration: 0.4)) { on.toggle() } } label: {
            Image(systemName: on ? "quote.bubble.fill" : "quote.bubble")
                .foregroundStyle(on ? Color.white : .white.opacity(0.45))
        }
        .buttonStyle(PressStyle())
        .frame(width: 24, height: 24)     // kapsül (24 pt) sığsın, alttan/üstten kırpılmasın
        .morph(on ? L("Sözleri kapat") : L("Sözleri aç"), trailing: true)
    }
}

// MARK: - Hover etiketleri

/// NSTrackingArea(.activeAlways): panel tuşa odaklanmamış (nonactivating) olsa da hover güvenilir çalışır.
struct HoverTracker: NSViewRepresentable {
    let onChange: (Bool) -> Void
    func makeNSView(context: Context) -> TrackerView { let v = TrackerView(); v.onChange = onChange; return v }
    func updateNSView(_ v: TrackerView, context: Context) { v.onChange = onChange }
}

final class TrackerView: NSView {
    var onChange: ((Bool) -> Void)?
    private var inside = false

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if window != nil {
            NotificationCenter.default.addObserver(self, selector: #selector(recheck), name: .mouseTick, object: nil)
        } else {
            set(false)
        }
    }
    deinit { NotificationCenter.default.removeObserver(self) }

    /// Enter/exit olayları hızlı harekette kaçabilir: durumu her zaman farenin gerçek konumundan doğrula.
    @objc func recheck() {
        guard let w = window, w.isVisible else { set(false); return }
        set(bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)))
    }

    private func set(_ v: Bool) {
        guard v != inside else { return }
        inside = v
        onChange?(v)
    }

    override func mouseEntered(with event: NSEvent) { recheck() }
    override func mouseExited(with event: NSEvent) { set(false) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct Tip: ViewModifier {
    let text: String
    let edge: VerticalEdge
    var leading = false                // true: ipucu düğmenin sol kenarına hizalanır (sol kenara yakın düğmelerde taşmasın)
    var trailing = false               // true: sağ kenara hizalanır (sağ kenara yakın düğmelerde)
    @State private var hovering = false
    @State private var show = false

    func body(content: Content) -> some View {
        content
            .background(HoverTracker { hovering = $0 })
            .overlay(alignment: leading ? (edge == .bottom ? .bottomLeading : .topLeading) : trailing ? (edge == .bottom ? .bottomTrailing : .topTrailing) : (edge == .bottom ? .bottom : .top)) {
                if show {
                    Text(text)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(.white.opacity(0.95)))
                        .fixedSize()
                        .offset(y: edge == .bottom ? 24 : -24)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: edge == .bottom ? .top : .bottom)))
                }
            }
            .zIndex(show ? 10 : 0)
            .task(id: hovering) {
                if hovering {
                    try? await Task.sleep(nanoseconds: 280_000_000)
                    if !Task.isCancelled { withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { show = true } }
                } else {
                    withAnimation(.easeOut(duration: 0.12)) { show = false }
                }
            }
    }
}

extension View {
    func tip(_ text: String, _ edge: VerticalEdge = .bottom, leading: Bool = false, trailing: Bool = false) -> some View { modifier(Tip(text: text, edge: edge, leading: leading, trailing: trailing)) }
}


/// Üzerine gelince simge yazıya dönüşür. Yazı düzene dahil değil (komşuları itmez), simgenin üstünde büyür.
struct TabButton: View {
    let tab: Tab
    let selected: Bool
    var leading = false          // soldaki ilk sekme: yazı sağa doğru açılır, notch kenarından taşmaz
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule().fill(.white.opacity(selected ? 0.18 : 0)).frame(width: 32, height: 26)
                Image(systemName: tab.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? .white : .white.opacity(0.45))
                    .opacity(hovering ? 0 : 1)
                    .scaleEffect(hovering ? 0.6 : 1)
            }
            .frame(width: 32, height: 26)
            .overlay(alignment: leading ? .leading : .center) {
                if hovering {
                    Text(tab.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(Capsule().fill(Color(white: 0.22)))
                        .transition(.scale(scale: 0.5, anchor: leading ? .leading : .center).combined(with: .opacity))
                }
            }
        }
        .buttonStyle(.plain)
        .background(HoverTracker { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { hovering = h } })
        .zIndex(hovering ? 10 : 0)
    }
}


/// Küçük simge butonları: üzerine gelince simgenin üstünde yazı kapsülü açılır (düzeni itmez, tıklamayı engellemez).
struct Morph: ViewModifier {
    let text: String
    var trailing = false       // kenardaki butonlar: yazı kapsülü içeri (sola) doğru açılır, taşmaz
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .overlay(alignment: trailing ? .trailing : .center) {
                if hovering {
                    Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(Color(white: 0.24)))
                        .allowsHitTesting(false)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .background(HoverTracker { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) { hovering = h } })
            .zIndex(hovering ? 10 : 0)
    }
}

extension View { func morph(_ text: String, trailing: Bool = false) -> some View { modifier(Morph(text: text, trailing: trailing)) } }


// MARK: - Yapay zeka sekmesi

struct AIView: View {
    @ObservedObject var ai = AIState.shared
    @ObservedObject var svc = AIService.shared
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 7) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(AIAction.chips) { a in
                        Button { ai.run(a) } label: {
                            Label(a.title, systemImage: a.icon).font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 9).frame(height: 24)
                                .background(Capsule().fill(.white.opacity(0.11)))
                        }.buttonStyle(PressStyle()).disabled(ai.busy)
                    }
                    if MediaService.shared.track != nil {
                        Button { ai.run(.song) } label: {
                            Label(AIAction.song.title, systemImage: AIAction.song.icon).font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(.white.opacity(0.11)))
                        }.buttonStyle(PressStyle()).disabled(ai.busy)
                    }
                    Button { ai.ocr() } label: {
                        Label("Ekrandan metin", systemImage: "text.viewfinder").font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(.white.opacity(0.11)))
                    }.buttonStyle(PressStyle()).disabled(ai.busy)
                }
            }
            .frame(height: 24)

            HStack(spacing: 6) {
                TextField("Metin yaz, panodan al veya bir şey sor…", text: $ai.input)
                    .textFieldStyle(.plain).font(.system(size: 12))
                    .focused($focused)
                    .onSubmit { ai.run(.ask) }
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.09)))
                Button {
                    if let t = ClipboardService.shared.items.first?.text { ai.input = t }
                } label: { Image(systemName: "doc.on.clipboard").frame(width: 28, height: 28).background(Circle().fill(.white.opacity(0.09))) }
                    .buttonStyle(PressStyle()).morph("Panodan al")
                Button { ai.run(.ask) } label: {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(.black)
                        .frame(width: 28, height: 28).background(Circle().fill(.white))
                }.buttonStyle(PressStyle()).disabled(ai.busy).morph(L("Sor"))
            }

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.06))
                if ai.busy {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Düşünüyor…").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
                        .padding(12)
                } else if let e = ai.error {
                    Text(e).font(.system(size: 11.5)).foregroundStyle(.orange).padding(12)
                } else if ai.output.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Bir eylem seç ya da soru sor").font(.system(size: 12, weight: .medium))
                        Text(svc.active() == .onDevice ? "Cihaz içi Apple modeli kullanılıyor (veri Mac'inden çıkmaz)"
                                                       : "\(svc.active().title) kullanılıyor")
                            .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
                        if svc.active() == .onDevice, let p = svc.onDeviceProblem {
                            Text(p).font(.system(size: 10.5)).foregroundStyle(.orange)
                        }
                    }.padding(12)
                } else {
                    ScrollView(showsIndicators: false) {
                        Text(ai.output).font(.system(size: 12.5)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 26)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        HStack(spacing: 8) {
                            Text(ai.providerLabel).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.35)).lineLimit(1)
                            Button { ClipboardService.shared.copyText(ai.output) } label: {
                                Label("Kopyala", systemImage: "doc.on.doc").font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 8).frame(height: 20).background(Capsule().fill(.white.opacity(0.14)))
                            }.buttonStyle(PressStyle())
                        }.padding(7)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: focused) { _, f in NotchState.shared.inputFocused = f }
        .onDisappear { NotchState.shared.inputFocused = false }
    }
}

// MARK: - Yapay zeka ayarları

struct AISettingsSection: View {
    @ObservedObject var svc = AIService.shared
    @AppStorage(Pref.aiProvider) var provider = "auto"
    @AppStorage(Pref.showAI) var showAI = true

    var body: some View {
        Toggle("Yapay zeka sekmesi ve düğmesi", isOn: $showAI)
        Picker("Kullanılacak model", selection: $provider) {
            Text("Otomatik (bağlı bulut model varsa o, yoksa cihaz içi)").tag("auto")
            Text("Cihaz içi (Apple)").tag("onDevice")
            ForEach([AIProvider.claude, .openai, .gemini]) { p in Text(p.title).tag(p.rawValue) }
        }
        HStack {
            Text("Cihaz içi model").font(.callout)
            Spacer()
            if let p = svc.onDeviceProblem { Text(p).font(.caption).foregroundStyle(.orange).multilineTextAlignment(.trailing) }
            else { Text("Hazır ✓ (anahtar gerekmez, veri Mac'inden çıkmaz)").font(.caption).foregroundStyle(.green) }
        }
        ForEach([AIProvider.claude, .openai, .gemini]) { p in ProviderRow(provider: p) }
        Text("Bulut modeli bağlamazsan tüm yapay zeka özellikleri cihaz içi Apple modeliyle çalışır. Bulut model bağlarsan metinler o sağlayıcıya gönderilir; API anahtarın Mac'in Anahtarlığı'nda saklanır ve kullandıkça kendi hesabından ücretlendirilir.")
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct ProviderRow: View {
    let provider: AIProvider
    @ObservedObject var svc = AIService.shared
    @State private var key = ""

    /// "Anahtarı console.anthropic.com/... adresinden alabilirsin." cümlesinde adres tıklanabilir bağlantı olur (her dilde).
    private var keyHint: AttributedString {
        var s = AttributedString(L("Anahtarı \(provider.keyPage) adresinden alabilirsin."))
        if let r = s.range(of: provider.keyPage), let u = URL(string: "https://" + provider.keyPage) {
            s[r].link = u
            s[r].underlineStyle = .single
        }
        return s
    }

    var body: some View {
        let _ = svc.revision
        let connected = svc.hasKey(provider)
        let busy = svc.busy.contains(provider.rawValue)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(provider.title).font(.headline)
                Spacer()
                Text(svc.status[provider.rawValue] ?? (connected ? L("Bağlı ✓") : L("Bağlı değil")))
                    .font(.caption).foregroundStyle(connected ? .green : .secondary).lineLimit(2).multilineTextAlignment(.trailing)
            }
            if connected {
                HStack {
                    Picker("Model", selection: Binding(get: { svc.model(provider) }, set: { svc.setModel($0, provider) })) {
                        ForEach(modelList, id: \.self) { Text($0).tag($0) }
                    }
                    Button("Yenile") { Task { await svc.refreshModels(provider) } }
                    Button("Bağlantıyı kes", role: .destructive) { svc.disconnect(provider) }
                }
            } else {
                HStack {
                    SecureField("API anahtarını yapıştır", text: $key)
                    Button(busy ? "Bağlanıyor…" : "Bağla") {
                        let k = key; key = ""
                        Task { await svc.connect(provider, key: k) }
                    }.disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
                Text(keyHint).font(.caption).foregroundStyle(.secondary).tint(.accentColor)
            }
        }
        .padding(.vertical, 2)
        .task { if connected, svc.models[provider.rawValue] == nil { await svc.refreshModels(provider) } }
    }

    var modelList: [String] {
        var l = svc.models[provider.rawValue] ?? []
        let cur = svc.model(provider)
        if !l.contains(cur) { l.insert(cur, at: 0) }
        return l
    }
}


/// Kapalı notch'u etkileyen ayar satırları: fare satırın üstündeyken notch kapalı hâlde gösterilir,
/// satırdan ayrılınca (kısa bir gecikmeyle) ayar önizlemesi için yeniden açılır.
extension View {
    func collapsesNotch() -> some View {
        onHover { NotchController.shared.previewCollapsed(editing: $0, hold: 1.5) }
    }
}
