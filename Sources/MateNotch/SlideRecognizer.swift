import CoreGraphics

/// Trackpad kenarında iki parmakla dikey kaydırmayı tanır. Konumlar 0…1 (sol alt köşe 0,0).
/// Yalnızca parmak konumlarına bakar; ses/parlaklık işini `TrackpadSlide` yapar.
struct SlideRecognizer {
    enum Side { case left, right }
    enum Phase: Equatable { case idle, candidate(Side), active(Side), rejected }

    var edge: CGFloat = 0.3                     // kenar bölgesinin genişliği
    static let slop: CGFloat = 0.02             // karar vermek için gereken yol
    static let perStep: CGFloat = 0.012         // %1 için gereken yol (boydan boya ≈ %80)

    private(set) var phase: Phase = .idle
    private var last: CGPoint?
    private var travel = CGPoint.zero

    /// Yeni kare. Geçilen %1'lik adımların sayısını döndürür: yukarı artı, aşağı eksi.
    mutating func frame(_ points: [CGPoint]) -> Int {
        guard points.count == 2 else {
            if points.isEmpty { phase = .idle }                                  // parmaklar kalktı
            else if points.count > 2 || phase != .idle { phase = .rejected }     // üçüncü parmak ya da biri kalktı: bu dokunuş bitti
            last = nil
            return 0
        }
        let c = CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
        defer { last = c }
        if phase == .idle {
            travel = .zero
            if points.allSatisfy({ $0.x > 1 - edge }) { phase = .candidate(.right) }
            else if points.allSatisfy({ $0.x < edge }) { phase = .candidate(.left) }
            else { phase = .rejected }                                           // ortada başlayan normal kaydırma
            return 0
        }
        guard let last else { return 0 }
        travel.x += c.x - last.x; travel.y += c.y - last.y
        switch phase {
        case .candidate(let side):
            guard max(abs(travel.x), abs(travel.y)) >= Self.slop else { return 0 }
            phase = abs(travel.y) > abs(travel.x) * 1.5 ? .active(side) : .rejected
            travel = .zero
            return 0
        case .active:
            let steps = Int(travel.y / Self.perStep)
            travel.y -= CGFloat(steps) * Self.perStep
            return steps
        default: return 0
        }
    }
}
