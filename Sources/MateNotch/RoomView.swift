import SwiftUI
import SceneKit

// MARK: - Işıklar sekmesindeki 3D oda: Room.scn + Room.json dosyalarından yüklenir (bkz. tools/export-room.sh).
// Lambaya tıklayınca açılıp kapanır, sürükleyince oda döner, iki parmakla yakınlaşır, çift tıkla görünüm sıfırlanır.

enum RoomModel {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Mate Notch/Room", isDirectory: true)
    }
    static var exists: Bool {
        ["Room.scn", "Room.json"].allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }
}

private struct RoomManifest: Decodable {
    struct Light: Decodable { let node: String; let intensity: CGFloat }
    struct Glow: Decodable { let material: String; let color: [CGFloat] }
    struct Lamp: Decodable { let id: String; let position: [CGFloat]; let lights: [Light]; let glow: [Glow] }
    let width: CGFloat
    let depth: CGFloat
    let lamps: [Lamp]
}

/// Yüklenen sahne ve kamera; notch her açıldığında yeniden okunmasın diye bir kez hazırlanır.
private final class RoomStage {
    static var cached: (stamp: Date, stage: RoomStage)?

    static func current() -> RoomStage? {
        let file = RoomModel.folder.appendingPathComponent("Room.scn")
        guard let stamp = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date else { return nil }
        if let c = cached, c.stamp == stamp { return c.stage }
        guard let stage = RoomStage() else { return nil }
        cached = (stamp, stage)
        return stage
    }

    let scene: SCNScene
    let camera = SCNNode()
    private let manifest: RoomManifest
    private var walls: [String: [SCNNode]] = [:]
    private var materials: [String: SCNMaterial] = [:]
    private var shown: Set<String>?
    private var yaw: CGFloat = 0, pitch: CGFloat = 0, distance: CGFloat = 0

    private init?() {
        guard let data = try? Data(contentsOf: RoomModel.folder.appendingPathComponent("Room.json")),
              let m = try? JSONDecoder().decode(RoomManifest.self, from: data),
              let s = try? SCNScene(url: RoomModel.folder.appendingPathComponent("Room.scn"), options: nil) else { return nil }
        manifest = m; scene = s
        s.rootNode.enumerateHierarchy { n, _ in
            if let name = n.name, name.hasPrefix("wall:") { walls[String(name.dropFirst(5)), default: []].append(n) }
            for mat in n.geometry?.materials ?? [] { if let k = mat.name, k.hasPrefix("glow:") { materials[k] = mat } }
        }
        let cam = SCNCamera()
        cam.zNear = 0.05; cam.zFar = 60
        cam.wantsHDR = true; cam.wantsExposureAdaptation = false
        cam.bloomIntensity = 0.7; cam.bloomThreshold = 0.9; cam.bloomBlurRadius = 10
        cam.fieldOfView = 32; cam.projectionDirection = .horizontal
        camera.camera = cam
        s.rootNode.addChildNode(camera)
        reset()
    }

    func setLamps(_ on: Set<String>, animated: Bool) {
        guard on != shown else { return }
        shown = on
        SCNTransaction.begin(); SCNTransaction.animationDuration = animated ? 0.35 : 0
        for lamp in manifest.lamps {
            let lit = on.contains(lamp.id)
            for l in lamp.lights { scene.rootNode.childNode(withName: l.node, recursively: true)?.light?.intensity = lit ? l.intensity : 0 }
            for g in lamp.glow where g.color.count == 3 {
                materials[g.material]?.emission.contents = lit ? NSColor(srgbRed: g.color[0], green: g.color[1], blue: g.color[2], alpha: 1) : NSColor.black
            }
        }
        SCNTransaction.commit()
    }

    func reset() { yaw = 1.42; pitch = 0.72; distance = 9.2; place(animated: true) }
    func rotate(dx: CGFloat, dy: CGFloat) { yaw -= dx * 0.01; pitch = min(1.45, max(0.3, pitch + dy * 0.01)); place() }
    func zoom(_ factor: CGFloat) { distance = min(15, max(4.5, distance / factor)); place() }

    private func place(animated: Bool = false) {
        let w = manifest.width, d = manifest.depth
        let x = w / 2 + distance * sin(yaw) * cos(pitch), z = d / 2 - 0.15 + distance * cos(yaw) * cos(pitch)
        SCNTransaction.begin(); SCNTransaction.animationDuration = animated ? 0.4 : 0
        camera.position = SCNVector3(x, 0.8 + distance * sin(pitch), z)
        camera.eulerAngles = SCNVector3(-pitch, yaw, 0)
        // Kameranın tarafında kalan duvarlar ve tavan gizlenir: oda maket gibi görünür.
        let visible: [String: Bool] = ["z0": z > 0, "zD": z < d, "x0": x > 0, "xW": x < w, "top": false]
        for (name, nodes) in walls { nodes.forEach { $0.opacity = visible[name] == false ? 0 : 1 } }
        SCNTransaction.commit()
    }

    /// Tıklanan noktaya en yakın lamba (28 pt içinde).
    func lamp(at p: CGPoint, in view: SCNView) -> String? {
        let hits = manifest.lamps.compactMap { lamp -> (String, CGFloat)? in
            guard lamp.position.count == 3 else { return nil }
            let s = view.projectPoint(SCNVector3(lamp.position[0], lamp.position[1], lamp.position[2]))
            guard s.z > 0, s.z < 1 else { return nil }
            return (lamp.id, hypot(s.x - p.x, s.y - p.y))
        }
        guard let best = hits.min(by: { $0.1 < $1.1 }), best.1 < 28 else { return nil }
        return best.0
    }
}

private final class RoomSCNView: SCNView {
    var stage: RoomStage?
    var onLamp: ((String) -> Void)?
    private var travelled: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { travelled = 0 }
    override func mouseDragged(with e: NSEvent) {
        travelled += abs(e.deltaX) + abs(e.deltaY)
        stage?.rotate(dx: e.deltaX, dy: e.deltaY)
    }
    override func mouseUp(with e: NSEvent) {
        guard travelled < 4 else { return }
        if let id = stage?.lamp(at: convert(e.locationInWindow, from: nil), in: self) { onLamp?(id) }
        else if e.clickCount == 2 { stage?.reset() }
    }
    override func magnify(with e: NSEvent) { stage?.zoom(1 + e.magnification) }
}

struct RoomView: NSViewRepresentable {
    let on: Set<String>
    let onLamp: (String) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = RoomSCNView()
        v.antialiasingMode = .multisampling4X
        v.backgroundColor = NSColor(srgbRed: 0.043, green: 0.047, blue: 0.063, alpha: 1)
        if let stage = RoomStage.current() {
            v.stage = stage; v.scene = stage.scene; v.pointOfView = stage.camera
            stage.setLamps(on, animated: false)
        }
        v.onLamp = onLamp
        return v
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let v = view as? RoomSCNView else { return }
        v.onLamp = onLamp
        v.stage?.setLamps(on, animated: true)
    }
}
