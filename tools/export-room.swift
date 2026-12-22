import SceneKit
import UIKit

// Nowlight'taki SceneKit oda modelini Mate Notch'un okuyacağı Room.scn + Room.json dosyalarına aktarır.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let room = RoomScene()
let W = RoomScene.W, D = RoomScene.D

var nodes: [SCNNode] = []
room.scene.rootNode.enumerateHierarchy { n, _ in nodes.append(n) }

// Duvarlar: kamerayı her yönden dışarı alıp hangisinin gizlendiğine bak.
let mid = SCNVector3(W / 2, 1, D / 2)
let probes: [(String, SCNVector3)] = [("z0", SCNVector3(mid.x, 1, -3)), ("zD", SCNVector3(mid.x, 1, D + 3)),
                                      ("x0", SCNVector3(-3, 1, mid.z)), ("xW", SCNVector3(W + 3, 1, mid.z)), ("top", SCNVector3(mid.x, 8, mid.z))]
for (name, p) in probes {
    room.updateVisibility(camera: mid, animated: false); SCNTransaction.flush()
    let before = nodes.map(\.opacity)
    room.updateVisibility(camera: p, animated: false); SCNTransaction.flush()
    for (i, n) in nodes.enumerated() where before[i] > 0.5 && n.opacity < 0.5 { n.name = "wall:\(name)" }
}
room.updateVisibility(camera: mid, animated: false)

// Lambalar: her birini tek başına yakıp hangi ışıkların ve malzemelerin değiştiğini bul.
var materials: [SCNMaterial] = []
for n in nodes { for m in n.geometry?.materials ?? [] where !materials.contains(where: { $0 === m }) { materials.append(m) } }
func allOff() { for id in room.lampPositions.keys { room.setLamp(id, on: false, animated: false) }; SCNTransaction.flush() }
func glow(_ m: SCNMaterial) -> [CGFloat] {
    guard let c = m.emission.contents as? UIColor else { return [] }
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return [r, g, b]
}
var lamps: [[String: Any]] = []
for (li, (id, pos)) in room.lampPositions.sorted(by: { $0.key < $1.key }).enumerated() {
    allOff()
    let off = nodes.map { $0.light?.intensity ?? 0 }, offGlow = materials.map(glow)
    room.setLamp(id, on: true, animated: false); SCNTransaction.flush()
    var lights: [[String: Any]] = [], glows: [[String: Any]] = []
    for (i, n) in nodes.enumerated() {
        if let l = n.light, l.intensity != off[i] { n.name = "light:\(li):\(lights.count)"; lights.append(["node": n.name!, "intensity": l.intensity]) }
    }
    for (i, m) in materials.enumerated() where glow(m) != offGlow[i] {
        m.name = "glow:\(li):\(glows.count)"; glows.append(["material": m.name!, "color": glow(m)])
    }
    lamps.append(["id": id, "position": [pos.x, pos.y, pos.z], "lights": lights, "glow": glows])
    print(id, "ışık:", lights.count, "parlayan malzeme:", glows.count)
}
allOff()
let manifest: [String: Any] = ["width": W, "depth": D, "lamps": lamps]
try! JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]).write(to: out.appendingPathComponent("Room.json"))
let ok = room.scene.write(to: out.appendingPathComponent("Room.scn"), options: nil, delegate: nil, progressHandler: nil)
print("Room.scn:", ok, "duvar düğümü:", nodes.filter { $0.name?.hasPrefix("wall:") == true }.count)
