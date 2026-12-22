import SwiftUI
import AppKit

// MARK: - Işıklar sekmesi: Nowlight köprüsüne (ev ağındaki ESP32) doğrudan bağlanıp odanın ışıklarını notch'tan aç/kapat.
// Protokol: github.com/Farukzbek/Nowlight (firmware/bridge): /api/state, /api/set, /api/setup. Yalnızca yerel ağ.

struct NowlightDevice: Identifiable, Equatable {
    let id: String          // "masa" | "yatak" | "led" | "d3"…
    var value: Int          // 1 açık, 0 kapalı, -1 bilinmiyor
    var linked: Bool        // düğüm köprüye bağlı mı
    var isLight: Bool       // servo "Tümü"ne katılmaz
}

@MainActor
final class Nowlight: ObservableObject {
    static let shared = Nowlight()
    private static let account = "nowlightToken"

    @Published var devices: [NowlightDevice] = []
    @Published var error: String?
    @Published var connecting = false
    @Published private(set) var connected = false
    @Published private(set) var names: [String: String] = UserDefaults.standard.dictionary(forKey: "nowlightNames") as? [String: String] ?? [:]
    @Published private(set) var icons: [String: String] = UserDefaults.standard.dictionary(forKey: "nowlightIcons") as? [String: String] ?? [:]
    @Published private(set) var hidden = Set(UserDefaults.standard.stringArray(forKey: "nowlightHidden") ?? [])

    /// Düzenleme modu: düğmelere basılmaz, yalnızca yerleri ve boyutları ayarlanır.
    @Published var editing = false { didSet { if editing != oldValue { NotchState.shared.inputFocused = editing } } }   // düzenlerken notch kapanmasın
    /// Sağda 3D oda (istenirse). Açıkken düğmeler sol yarıda kalır ve kendi düzenini kullanır.
    @Published var showRoom = UserDefaults.standard.bool(forKey: "nowlightShowRoom") {
        didSet { UserDefaults.standard.set(showRoom, forKey: "nowlightShowRoom"); layout = Self.savedLayout() }
    }
    @Published private(set) var layout: [String: TileRect] = Nowlight.savedLayout()

    nonisolated static var roomActive: Bool { UserDefaults.standard.bool(forKey: "nowlightShowRoom") && RoomModel.exists }
    nonisolated private static var layoutKey: String { roomActive ? "nowlightLayoutRoom" : "nowlightLayout" }
    nonisolated private static func savedLayout() -> [String: TileRect] {
        UserDefaults.standard.data(forKey: layoutKey).flatMap { try? JSONDecoder().decode([String: TileRect].self, from: $0) } ?? [:]
    }

    func place(_ rects: [String: TileRect]) {
        layout.merge(rects) { _, new in new }
        if let d = try? JSONEncoder().encode(layout) { UserDefaults.standard.set(d, forKey: Self.layoutKey) }
    }
    func resetLayout() { layout = [:]; UserDefaults.standard.removeObject(forKey: Self.layoutKey) }

    private var token: String?
    private var holdUntil = Date.distantPast     // komuttan hemen sonra gelen eski durum, düğmeyi geri çevirmesin

    private init() {
        // Geliştirme: `-nowlightHost 127.0.0.1:8089 -nowlightToken test` ile sahte köprüye bağlanılır.
        token = UserDefaults.standard.string(forKey: Self.account) ?? Keychain.get(Self.account)
        connected = token != nil
    }

    var host: String {
        get { UserDefaults.standard.string(forKey: "nowlightHost") ?? "nowlight.local" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespaces), forKey: "nowlightHost"); objectWillChange.send() }
    }

    var visibleDevices: [NowlightDevice] { devices.filter { !hidden.contains($0.id) } }

    // MARK: Cihaz adları ve simgeleri (köprü bunları tutmaz, burada saklanır)

    static let symbols = ["lightbulb.fill", "lightbulb.2.fill", "lamp.desk.fill", "lamp.table.fill", "lamp.floor.fill", "lamp.ceiling.fill",
                          "light.ribbon.fill", "bed.double.fill", "sofa.fill", "tv.fill", "desktopcomputer", "fan.fill", "powerplug.fill", "gearshape.2.fill"]

    func defaultName(_ id: String) -> String {
        switch id {
        case "masa": return L("Masa lambası")
        case "yatak": return L("Yatak lambası")
        case "led": return L("LED şerit")
        default: return L("Işık \(Int(id.dropFirst()) ?? 0)")
        }
    }
    func name(_ id: String) -> String { names[id].flatMap { $0.isEmpty ? nil : $0 } ?? defaultName(id) }
    func icon(_ d: NowlightDevice) -> String {
        if let i = icons[d.id] { return i }
        switch d.id {
        case "masa": return "lamp.desk.fill"
        case "yatak": return "bed.double.fill"
        case "led": return "light.ribbon.fill"
        default: return d.isLight ? "lightbulb.fill" : "gearshape.2.fill"
        }
    }
    func rename(_ id: String, _ value: String) { names[id] = value; UserDefaults.standard.set(names, forKey: "nowlightNames") }
    func setIcon(_ id: String, _ value: String) { icons[id] = value; UserDefaults.standard.set(icons, forKey: "nowlightIcons") }
    func setHidden(_ id: String, _ value: Bool) {
        if value { hidden.insert(id) } else { hidden.remove(id) }
        UserDefaults.standard.set(Array(hidden), forKey: "nowlightHidden")
    }

    // MARK: Köprü

    private struct Failure: Error { let message: String }

    private func call(_ path: String, method: String = "GET", query: [String: String] = [:], token: String?) async throws -> [String: Any] {
        var c = URLComponents()
        c.scheme = "http"
        let parts = host.split(separator: ":", maxSplits: 1)
        c.host = String(parts.first ?? "")
        if parts.count == 2 { c.port = Int(parts[1]) }
        c.path = path
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        let unreachable = Failure(message: L("Köprüye ulaşılamıyor. Evdeki Wi-Fi'ye bağlı mısın?"))
        guard let url = c.url, c.host?.isEmpty == false else { throw unreachable }
        var r = URLRequest(url: url, timeoutInterval: 5)
        r.httpMethod = method
        if let token { r.setValue(token, forHTTPHeaderField: "X-Token") }
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: r) }
        catch let e as URLError where e.code == .cancelled { throw CancellationError() }
        catch { throw unreachable }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw Failure(message: L("Köprü anahtarı kabul etmedi. Ayarlar'dan yeniden bağlan.")) }
        if status == 403 { throw Failure(message: L("Kurulum penceresi kapalı. Köprüdeki BOOT tuşuna 2 saniye basılı tut, sonra tekrar dene.")) }
        guard (200..<300).contains(status), let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure(message: L("Köprüden beklenmeyen cevap geldi."))
        }
        return json
    }

    func refresh() async {
        guard let token else { return }
        do {
            let s = try await call("/api/state", token: token)
            guard Date() >= holdUntil else { return }
            devices = Self.parse(s)
            error = nil
        } catch let f as Failure { error = f.message }
        catch {}
    }

    static func parse(_ s: [String: Any]) -> [NowlightDevice] {
        let links = s["links"] as? [String: Bool] ?? [:]
        let roles = s["roles"] as? [String: String] ?? [:]
        var values: [(String, Int)] = []
        if s["legacy"] as? Bool ?? true {                              // kişisel köprü: sabit üç ışık
            for id in ["masa", "yatak", "led"] { if let v = s[id] as? Int { values.append((id, v)) } }
        }
        let added = s["devices"] as? [String: Int] ?? [:]
        values += added.keys.sorted().map { ($0, added[$0] ?? -1) }
        return values.compactMap { id, v in
            let role = roles[id] ?? "light"
            guard role != "pir" else { return nil }                    // hareket sensörü açılıp kapanmaz
            return NowlightDevice(id: id, value: v, linked: links[id == "led" ? "masa" : id] ?? true, isLight: role == "light")
        }
    }

    func toggle(_ d: NowlightDevice) { send(d.id, on: d.value != 1) }
    func setAll(_ on: Bool) { send("all", on: on) }

    private func send(_ id: String, on: Bool) {
        guard let token else { return }
        holdUntil = Date().addingTimeInterval(1.0)
        for i in devices.indices where id == "all" ? devices[i].isLight : devices[i].id == id { devices[i].value = on ? 1 : 0 }
        Task {
            do {
                _ = try await call("/api/set", method: "POST", query: ["dev": id, "val": on ? "1" : "0"], token: token)
                error = nil
            } catch let f as Failure { error = f.message; holdUntil = .distantPast }
            catch {}
            try? await Task.sleep(for: .seconds(1.1))
            await refresh()
        }
    }

    /// Köprünün kurulum penceresi açıkken (BOOT tuşu 2 sn) anahtarı kendisi alır.
    func connect() {
        connecting = true; error = nil
        Task {
            do {
                let s = try await call("/api/setup", token: nil)
                guard s["name"] as? String == "nowlight-bridge", let t = s["token"] as? String else {
                    throw Failure(message: L("Köprüden beklenmeyen cevap geldi."))
                }
                save(t)
                await refresh()
            } catch let f as Failure { error = f.message }
            catch {}
            connecting = false
        }
    }

    /// Anahtarı elle girerek bağlanma: önce köprüde denenir, kabul edilirse saklanır.
    func connect(token t: String) {
        let t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        connecting = true; error = nil
        Task {
            do {
                let s = try await call("/api/state", token: t)
                save(t)
                devices = Self.parse(s)
            } catch let f as Failure { error = f.message }
            catch {}
            connecting = false
        }
    }

    private func save(_ t: String) { Keychain.set(t, Self.account); token = t; connected = true }

    func disconnect() {
        Keychain.delete(Self.account)
        token = nil; connected = false; devices = []; error = nil
    }
}

// MARK: - Notch sekmesi

struct NowlightTabView: View {
    @ObservedObject var store = Nowlight.shared

    var body: some View {
        Group {
            if !store.connected { setup }
            else if store.devices.isEmpty {
                if let e = store.error { message(e) }
                else { ProgressView().controlSize(.small).tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity) }
            } else { board }
        }
        .task {
            while !Task.isCancelled {
                if NotchState.shared.isOpen { await store.refresh() }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .onReceive(NotchState.shared.$isOpen) { if !$0 { store.editing = false } }
        .onDisappear { store.editing = false }
    }

    private var board: some View {
        let list = store.visibleDevices
        let lights = list.filter(\.isLight)
        let anyOn = lights.contains { $0.value == 1 }
        var items = list.map { d in
            NowlightItem(id: d.id, title: store.name(d.id), icon: store.icon(d), on: d.value == 1, linked: d.linked, device: d) { store.toggle(d) }
        }
        if lights.count > 1 {
            items.append(NowlightItem(id: "all", title: anyOn ? L("Tümünü kapat") : L("Tümünü aç"), icon: "power", on: anyOn, linked: true, device: nil) { store.setAll(!anyOn) })
        }
        let room = store.showRoom && RoomModel.exists
        return HStack(spacing: 12) {
            NowlightBoard(items: items)
            if room {
                RoomView(on: Set(store.devices.filter { $0.value == 1 }.map(\.id))) { id in
                    if !store.editing, let d = store.devices.first(where: { $0.id == id }) { store.toggle(d) }
                }
                .frame(width: 270)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.vertical, 2)
            }
        }
            .overlay(alignment: .bottom) {
                if let e = store.error, !store.editing {
                    Text(e).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2).multilineTextAlignment(.center).allowsHitTesting(false)
                }
            }
    }

    private var setup: some View {
        VStack(spacing: 10) {
            Image(systemName: "lightbulb.fill").font(.system(size: 26)).foregroundStyle(Color(red: 1, green: 0.79, blue: 0.24))
            Text("Köprüdeki BOOT tuşuna 2 saniye basılı tut, sonra Bağlan'a bas.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
            if let e = store.error { Text(e).font(.system(size: 10)).foregroundStyle(.orange).multilineTextAlignment(.center) }
            HStack(spacing: 8) {
                Button { store.connect() } label: {
                    Group {
                        if store.connecting { ProgressView().controlSize(.mini) }
                        else { Text("Bağlan").font(.system(size: 11, weight: .semibold)) }
                    }
                    .frame(width: 80, height: 26).foregroundStyle(.black).background(Capsule().fill(.white))
                }.disabled(store.connecting)
                Button { SettingsWindow.show() } label: {
                    Text("Ayarlar").font(.system(size: 11, weight: .medium)).frame(width: 80, height: 26).background(Capsule().fill(.white.opacity(0.12)))
                }
            }
            .buttonStyle(PressStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func message(_ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 22)).foregroundStyle(.orange)
            Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct NowlightItem: Identifiable {
    let id: String
    let title: String
    let icon: String
    let on: Bool
    let linked: Bool
    let device: NowlightDevice?     // "Tümü" düğmesinde yok
    let action: () -> Void
}

/// Izgaradaki yer ve boyut (birim: kare).
struct TileRect: Codable, Equatable {
    var x: Int, y: Int, w: Int, h: Int

    static var columns: Int { Nowlight.roomActive ? 6 : 12 }
    static let rows = 4

    var inside: Bool { x >= 0 && y >= 0 && w >= 1 && h >= 1 && x + w <= Self.columns && y + h <= Self.rows }
    func overlaps(_ o: TileRect) -> Bool { x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h }

    /// Her düğmeye yer: kayıtlı yeri boşsa orası, değilse sığdığı ilk boşluk (önce 2×2, yer kalmadıysa küçülür).
    static func arrange(_ ids: [String], saved: [String: TileRect]) -> [String: TileRect] {
        var out: [String: TileRect] = [:]
        func free(_ r: TileRect) -> Bool { r.inside && !out.values.contains { $0.overlaps(r) } }
        for id in ids { if let r = saved[id], free(r) { out[id] = r } }
        for id in ids where out[id] == nil {
            for (w, h) in [(2, 2), (2, 1), (1, 1)] {
                let spot = (0...(rows - h)).lazy.flatMap { y in (0...(columns - w)).lazy.map { x in TileRect(x: x, y: y, w: w, h: h) } }.first(where: free)
                if let spot { out[id] = spot; break }
            }
        }
        return out
    }
}

/// Noktalı ızgara: normalde düğmeler çalışır; düzenleme modunda sürüklenerek taşınır, sağ alt köşeden boyutlandırılır.
struct NowlightBoard: View {
    let items: [NowlightItem]
    @ObservedObject var store = Nowlight.shared
    @State private var drag: (id: String, offset: CGSize, target: TileRect, valid: Bool)?

    var body: some View {
        GeometryReader { g in
            let cw = g.size.width / CGFloat(TileRect.columns), ch = g.size.height / CGFloat(TileRect.rows)
            let rects = TileRect.arrange(items.map(\.id), saved: store.layout)
            ZStack(alignment: .topLeading) {
                if store.editing {
                    Canvas { ctx, _ in                                 // karelerin birleştiği yerlere birer nokta
                        for i in 0...TileRect.columns {
                            for j in 0...TileRect.rows {
                                let p = CGPoint(x: CGFloat(i) * cw + 2, y: CGFloat(j) * ch + 2)
                                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3)), with: .color(.white.opacity(0.35)))
                            }
                        }
                    }
                    .frame(width: g.size.width + 4, height: g.size.height + 4)      // kenardaki noktalar yarım kalmasın
                    .offset(x: -2, y: -2)
                    .transition(.opacity)
                }
                if let d = drag {                                       // bırakınca oturacağı yer
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(d.valid ? Color.white.opacity(0.7) : Color.red.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .frame(width: CGFloat(d.target.w) * cw - 6, height: CGFloat(d.target.h) * ch - 6)
                        .offset(x: CGFloat(d.target.x) * cw + 3, y: CGFloat(d.target.y) * ch + 3)
                }
                ForEach(items) { item in
                    if let r = rects[item.id] {
                        tile(item, r, rects: rects, cw: cw, ch: ch)
                    }
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: store.layout)
        }
        .padding(.vertical, 2)
        .coordinateSpace(name: "nowlightBoard")
        .animation(.easeOut(duration: 0.2), value: store.editing)
    }

    @ViewBuilder
    private func tile(_ item: NowlightItem, _ r: TileRect, rects: [String: TileRect], cw: CGFloat, ch: CGFloat) -> some View {
        let moving = drag?.id == item.id ? drag?.offset ?? .zero : .zero
        let w = CGFloat(r.w) * cw - 6, h = CGFloat(r.h) * ch - 6
        Group {
            if store.editing {
                NowlightTile(item: item, interactive: false)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.55), lineWidth: 1))
                    .contentShape(Rectangle())
                    .gesture(move(item.id, r, rects: rects, cw: cw, ch: ch))
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 8, weight: .bold)).foregroundStyle(.black)
                            .frame(width: 17, height: 17).background(Circle().fill(.white)).shadow(radius: 2)
                            .padding(5).contentShape(Rectangle())
                            .offset(x: 7, y: 7)
                            .highPriorityGesture(resize(item.id, r, rects: rects, cw: cw, ch: ch))
                    }
            } else {
                Button(action: item.action) { NowlightTile(item: item, interactive: true) }
                    .buttonStyle(PressStyle())
                    .contextMenu {
                        if let d = item.device {
                            Menu("Simgeyi değiştir") {
                                ForEach(Nowlight.symbols, id: \.self) { s in
                                    Button { store.setIcon(d.id, s) } label: { Image(systemName: s) }
                                }
                            }
                            Button("Adını değiştir") { SettingsWindow.show() }
                            Button("Gizle") { store.setHidden(d.id, true) }
                        }
                    }
            }
        }
        .frame(width: w, height: h)
        .offset(x: CGFloat(r.x) * cw + 3 + moving.width, y: CGFloat(r.y) * ch + 3 + moving.height)
        .zIndex(drag?.id == item.id ? 2 : 1)
    }

    private func fits(_ t: TileRect, _ id: String, _ rects: [String: TileRect]) -> Bool {
        t.inside && !rects.contains { $0.key != id && $0.value.overlaps(t) }
    }

    private func move(_ id: String, _ r: TileRect, rects: [String: TileRect], cw: CGFloat, ch: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("nowlightBoard"))
            .onChanged { v in
                var t = r
                t.x = min(max(r.x + Int((v.translation.width / cw).rounded()), 0), TileRect.columns - r.w)
                t.y = min(max(r.y + Int((v.translation.height / ch).rounded()), 0), TileRect.rows - r.h)
                drag = (id, v.translation, t, fits(t, id, rects))
            }
            .onEnded { _ in finish(rects) }
    }

    private func resize(_ id: String, _ r: TileRect, rects: [String: TileRect], cw: CGFloat, ch: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("nowlightBoard"))
            .onChanged { v in
                var t = r
                t.w = min(max(r.w + Int((v.translation.width / cw).rounded()), 1), TileRect.columns - r.x)
                t.h = min(max(r.h + Int((v.translation.height / ch).rounded()), 1), TileRect.rows - r.y)
                drag = (id, .zero, t, fits(t, id, rects))
            }
            .onEnded { _ in finish(rects) }
    }

    /// Boş yere bırakıldıysa kaydet (diğer düğmelerin şu anki yeri de sabitlenir), doluysa eski yerine döner.
    private func finish(_ rects: [String: TileRect]) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if let d = drag, d.valid {
                var all = rects
                all[d.id] = d.target
                store.place(all)
            }
            drag = nil
        }
    }
}

/// Düğmenin görünümü: boyutuna göre simge ve ad büyür; çok küçükse yalnızca simge.
struct NowlightTile: View {
    let item: NowlightItem
    let interactive: Bool
    @State private var hover = false

    var body: some View {
        let amber = Color(red: 1.00, green: 0.79, blue: 0.24)
        let hot = hover && interactive
        GeometryReader { g in
            let showTitle = g.size.height >= 54 && g.size.width >= 52
            let iconSize = max(13, min(g.size.width * 0.42, g.size.height * (showTitle ? 0.38 : 0.52), 56))
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(item.on ? amber : Color.white.opacity(hot ? 0.16 : 0.10))
                    .shadow(color: amber.opacity(item.on ? (hot ? 0.6 : 0.3) : 0), radius: item.on ? 7 : 0)
                VStack(spacing: 4) {
                    Image(systemName: item.icon).font(.system(size: iconSize, weight: .semibold))
                    if showTitle {
                        Text(item.title).font(.system(size: 10, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8).padding(.horizontal, 4)
                    }
                }
                .foregroundStyle(item.on ? Color.black.opacity(0.8) : .white.opacity(0.75))
            }
        }
        .overlay(alignment: .topTrailing) {
            if !item.linked { Image(systemName: "exclamationmark.circle.fill").font(.system(size: 13)).foregroundStyle(.orange).offset(x: 4, y: -4) }
        }
        .contentShape(Rectangle())
        .opacity(item.linked ? 1 : 0.55)
        .scaleEffect(hot ? 1.03 : 1)
        .background(HoverTracker { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } })
        .animation(.easeOut(duration: 0.2), value: item.on)
    }
}

/// Üst çubuktaki "Düzenle / Bitti" düğmesi (yalnızca Işıklar sekmesinde).
struct NowlightEditButton: View {
    @ObservedObject var store = Nowlight.shared

    var body: some View {
        if store.connected && !store.devices.isEmpty {
            HStack(spacing: 6) {
                if RoomModel.exists && !store.editing {
                    Button { withAnimation(.snappy(duration: 0.25)) { store.showRoom.toggle() } } label: {
                        Image(systemName: store.showRoom ? "cube.fill" : "cube").foregroundStyle(store.showRoom ? Color.white : .white.opacity(0.5))
                    }.morph(L("3D oda"))
                }
                if store.editing {
                    Button { withAnimation { store.resetLayout() } } label: {
                        Image(systemName: "arrow.counterclockwise").foregroundStyle(.white.opacity(0.6))
                    }.morph(L("Sıfırla"))
                }
                Button { withAnimation(.snappy(duration: 0.2)) { store.editing.toggle() } } label: {
                    Text(store.editing ? L("Bitti") : L("Düzenle")).font(.system(size: 10.5, weight: .semibold)).fixedSize()
                        .padding(.horizontal, 9).frame(height: 20)
                        .foregroundStyle(store.editing ? Color.black : .white.opacity(0.85))
                        .background(Capsule().fill(store.editing ? Color.white : .white.opacity(0.14)))
                }
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Ayarlar

struct NowlightSettingsRows: View {
    @ObservedObject var store = Nowlight.shared
    @State private var host = Nowlight.shared.host
    @State private var token = ""

    var body: some View {
        TextField("Köprü adresi", text: $host).onChange(of: host) { _, v in store.host = v }
        if store.connected {
            HStack {
                Label("Köprü bağlı", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Spacer()
                Button("Bağlantıyı kaldır") { store.disconnect() }
            }
            ForEach(store.devices) { d in
                HStack {
                    Toggle("", isOn: Binding(get: { !store.hidden.contains(d.id) }, set: { store.setHidden(d.id, !$0) })).labelsHidden()
                    TextField(store.defaultName(d.id), text: Binding(get: { store.names[d.id] ?? "" }, set: { store.rename(d.id, $0) }))
                }
            }
        } else {
            Text("Köprüdeki BOOT tuşuna 2 saniye basılı tut, sonra Bağlan'a bas.").font(.caption).foregroundStyle(.secondary)
            Button("Bağlan") { store.connect() }.disabled(store.connecting)
            HStack {
                SecureField("Ya da köprü anahtarını yapıştır", text: $token)
                Button("Kaydet") { store.connect(token: token) }.disabled(token.isEmpty || store.connecting)
            }
        }
        if let e = store.error { Text(e).font(.caption).foregroundStyle(.orange) }
        Toggle("3D oda modelini göster", isOn: $store.showRoom).disabled(!RoomModel.exists)
        if !RoomModel.exists {
            Text("Model dosyası yok. Room.scn ve Room.json dosyaları Uygulama Desteği › Mate Notch › Room klasöründe olmalı.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Color.clear.frame(height: 0).task { await store.refresh() }
    }
}
