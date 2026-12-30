import SwiftUI

/// The time of day, for whatever follows it.
public enum LumaSky {
    /// An hour to use in place of the clock's. Development only: the same in every picture.
    public static var fixedHour: Double?

    public static func hour(of date: Date = Date()) -> Double {
        if let fixedHour { return fixedHour }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }
}

/// What stands behind a widget, the Lock Screen card and a shared picture: the ground of the app, with the
/// rings of the printed sea in one corner.
public struct LumaDayField: View {
    public init() {}

    public var body: some View {
        ZStack {
            Luma.deep
            Canvas { ctx, size in
                for (cx, cy) in [(size.width - 18, size.height + 4), (size.width - 78, size.height + 4), (size.width - 48, size.height - 26), (size.width + 12, size.height - 26)] {
                    for r in stride(from: CGFloat(30), to: 4, by: -8) {
                        let ring = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                        ctx.fill(ring, with: .color(Luma.deep))
                        ctx.stroke(ring, with: .color(Luma.slate.opacity(0.8)), lineWidth: 1)
                    }
                }
            }
        }
    }
}
