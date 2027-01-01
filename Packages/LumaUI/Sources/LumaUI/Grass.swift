import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// The grass on the hills of a scene (`Meadow`), bent and drawn off the main thread. It is shown in slices, cut
// where something stands in it, so that what grows behind an animal is behind it and what grows before it is
// before its feet.

final class GrassNode: SKNode {
    /// The meadow itself, which belongs to `queue`.
    private final class Field: @unchecked Sendable { var meadow: Meadow?; var isMissing = false }
    private static let queue = DispatchQueue(label: "luma.grass", qos: .userInitiated)
    /// How many of its pixels there are to one of the picture's.
    private static let fine = 2.0

    private struct Slice { let image: CGImage; let top: Double, high: Double, z: Double }
    private let field = Field()
    private let name_: String
    /// What stands in the scene and is too large for the grass before it to be drawn behind it.
    private let fixed: [Double]
    private let foot: Double
    private var slices: [SKSpriteNode] = []
    private var time = 0.0, turn = 0, isDrawing = false
    /// Whether there is grass to be seen yet.
    private(set) var isUp = false
    /// Snow on it, while there is any.
    var frost: SKShader?

    /// `foot` is the height in the picture that the bottom of the view stands at.
    init(_ place: PetField.Place, foot: CGFloat) {
        name_ = place.rawValue
        self.foot = Double(foot)
        switch place {
        case .fuel: fixed = [390, 404]
        case .train: fixed = [428]
        case .today, .sleep, .lab: fixed = []
        }
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    /// `cuts` are the heights in the picture that someone stands at. `then` is told once the grass is drawn round
    /// them, which is the moment for them to take those places in the order of things.
    func grow(_ dt: Double, wind: (Double) -> Double, light: (t: Double, flow: Double, blow: Double), treads: [MeadowTread], cuts: [Double], unit: CGFloat, still: Bool, then: @escaping () -> Void) {
        time += dt
        turn += 1
        guard !isDrawing, !field.isMissing, !(still && isUp && cuts == last) else { return }
        // Half as often as the screen changes is as smooth as grass is; less still when the phone is saving power.
        guard !isUp || turn % (ProcessInfo.processInfo.isLowPowerModeEnabled ? 4 : 2) == 0 else { return }
        let gone = time, first = !isUp, field = field, name = name_, fine = GrassNode.fine * Double(unit), foot = foot
        let airs = (0..<14).map { wind(Double($0) * 30) }
        var at = [Double]()
        for c in (fixed + cuts).sorted() where c > (at.last ?? -1) + 0.05 { at.append(c) }
        last = cuts
        time = 0
        isDrawing = true
        GrassNode.queue.async { [weak self] in
            if field.meadow == nil {
                field.meadow = LumaFiles.folder("Painted").flatMap { try? Data(contentsOf: $0.appendingPathComponent(name + ".lgr")) }.flatMap { Meadow($0) }
                guard field.meadow != nil else { field.isMissing = true; return }
            }
            guard let m = field.meadow else { return }
            // It has been blowing here for a while already.
            for _ in 0..<(first ? 90 : 1) { m.step(first ? 1.0 / 30 : gone, wind: airs, treads: treads, t: light.t, flow: light.flow, blow: light.blow) }
            let reach = m.tall * 1.15, end = min(m.bottom, foot + reach) + 0.01
            var from = m.top - 1, out: [Slice] = []
            for to in at.filter({ $0 > m.top && $0 < end }) + [end] {
                let top = max(from, m.top) - reach, high = min(to, end) + 1.5 - top
                let wide = Int((390 * fine).rounded()), tall = Int((high * fine).rounded(.up))
                let p = m.drawn(wide: wide, high: tall, scale: fine, top: top, from: from, to: to)
                if let image = CreatureBodies.image(p, wide: wide, high: tall) { out.append(Slice(image: image, top: top, high: Double(tall) / fine, z: to == end ? 640 : to - 0.01)) }
                from = to
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isDrawing = false
                self.show(out, unit: unit)
                self.isUp = true
                then()
            }
        }
    }
    private var last: [Double] = [-1]

    private func show(_ all: [Slice], unit: CGFloat) {
        while slices.count < all.count {
            let n = SKSpriteNode()
            n.anchorPoint = CGPoint(x: 0, y: 1)
            addChild(n)
            slices.append(n)
        }
        for (i, n) in slices.enumerated() {
            guard i < all.count else { n.isHidden = true; continue }
            let s = all[i]
            n.isHidden = false
            n.texture = SKTexture(cgImage: s.image)
            n.size = CGSize(width: 390 * unit, height: CGFloat(s.high) * unit)
            n.position = CGPoint(x: 0, y: CGFloat(foot - s.top) * unit)
            n.zPosition = CGFloat(s.z)
            if n.shader !== frost { n.shader = frost }
        }
    }
}
