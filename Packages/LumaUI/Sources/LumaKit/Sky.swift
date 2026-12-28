import SwiftUI

/// The sky behind every screen. It follows the clock: deep blue at night, violet and rose at dawn, a
/// dark clear blue by day, plum and copper at dusk. It says what time it is and nothing about the
/// athlete's figures. Every stop is dark enough for white text to stand on.
public struct LumaSky: Equatable, Sendable {
    public struct RGB: Equatable, Sendable {
        public var r: Double, g: Double, b: Double
        public init(_ hex: UInt32) {
            r = Double((hex >> 16) & 0xFF) / 255; g = Double((hex >> 8) & 0xFF) / 255; b = Double(hex & 0xFF) / 255
        }
        func mixed(_ o: RGB, _ t: Double) -> RGB {
            var c = self
            c.r += (o.r - r) * t; c.g += (o.g - g) * t; c.b += (o.b - b) * t
            return c
        }
        public var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
    }

    public var top: RGB, middle: RGB, low: RGB
    /// The light near the horizon, or the moon's.
    public var glow: RGB
    /// How far along its path the sun is, 0 at sunrise and 1 at sunset; nil at night.
    public var sun: Double?
    /// 0 by day, 1 in the dark.
    public var dark: Double

    private struct Key { let hour: Double, top: RGB, middle: RGB, low: RGB, glow: RGB, dark: Double }

    private static let keys: [Key] = [
        Key(hour: 0, top: RGB(0x0A0E2C), middle: RGB(0x171A4C), low: RGB(0x2A2160), glow: RGB(0x8F9BFF), dark: 1),
        Key(hour: 4.5, top: RGB(0x0B1030), middle: RGB(0x1D1C50), low: RGB(0x3A2464), glow: RGB(0xA08FFF), dark: 1),
        Key(hour: 6.5, top: RGB(0x191B4E), middle: RGB(0x4A2C68), low: RGB(0x824060), glow: RGB(0xFFA27A), dark: 0.35),
        Key(hour: 9, top: RGB(0x0C2850), middle: RGB(0x17466F), low: RGB(0x2A5C78), glow: RGB(0xFFE2A8), dark: 0),
        Key(hour: 14.5, top: RGB(0x0A2648), middle: RGB(0x114268), low: RGB(0x1D5C76), glow: RGB(0xE8F6FF), dark: 0),
        Key(hour: 17, top: RGB(0x1C2250), middle: RGB(0x50305F), low: RGB(0x8A4640), glow: RGB(0xFFB066), dark: 0.1),
        Key(hour: 19, top: RGB(0x1E1A4A), middle: RGB(0x4C2A5E), low: RGB(0x7A3A50), glow: RGB(0xFF8A6A), dark: 0.5),
        Key(hour: 21, top: RGB(0x0E1236), middle: RGB(0x211E56), low: RGB(0x3A2766), glow: RGB(0xA08FFF), dark: 1),
        Key(hour: 24, top: RGB(0x0A0E2C), middle: RGB(0x171A4C), low: RGB(0x2A2160), glow: RGB(0x8F9BFF), dark: 1),
    ]

    public init(hour: Double) {
        let h = min(23.999, max(0, hour))
        let i = max(0, (LumaSky.keys.firstIndex { $0.hour > h } ?? 1) - 1)
        let a = LumaSky.keys[i], b = LumaSky.keys[min(i + 1, LumaSky.keys.count - 1)]
        let raw = b.hour > a.hour ? (h - a.hour) / (b.hour - a.hour) : 0
        let t = raw * raw * (3 - 2 * raw)
        top = a.top.mixed(b.top, t); middle = a.middle.mixed(b.middle, t); low = a.low.mixed(b.low, t)
        glow = a.glow.mixed(b.glow, t)
        dark = a.dark + (b.dark - a.dark) * t
        sun = h >= 6 && h <= 19 ? (h - 6) / 13 : nil
    }

    /// An hour to draw in place of the clock's. Development only: the same sky in every picture.
    public static var fixedHour: Double?

    public static func hour(of date: Date = Date()) -> Double {
        if let fixedHour { return fixedHour }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }
    public static func now(_ date: Date = Date()) -> LumaSky { LumaSky(hour: hour(of: date)) }
}

/// The sky drawn: three stops, the sun or the moon's light where it would stand, and stars at night.
public struct LumaSkyView: View {
    var sky: LumaSky
    /// A screen's own light, spilling in from the top.
    var tint: Color?
    var strength: Double

    public init(sky: LumaSky, tint: Color? = nil, strength: Double = 1) {
        self.sky = sky; self.tint = tint; self.strength = strength
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            // The sun climbs from the left edge to the top and down to the right.
            let along = sky.sun ?? 0.8
            let x = 0.08 + along * 0.84
            let y = 0.34 - sin(along * .pi) * 0.30
            ZStack {
                LinearGradient(stops: [.init(color: sky.top.color, location: 0), .init(color: sky.middle.color, location: 0.52),
                                       .init(color: sky.low.color, location: 1)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [sky.glow.color.opacity(sky.sun == nil ? 0.16 : 0.30), sky.glow.color.opacity(0.06), sky.glow.color.opacity(0)],
                               center: UnitPoint(x: x, y: y), startRadius: 0, endRadius: w * 0.95)
                if let tint {
                    RadialGradient(colors: [tint.opacity(0.24 * strength), tint.opacity(0)],
                                   center: UnitPoint(x: 0.75, y: 0.02), startRadius: 0, endRadius: w * 1.05)
                }
                if sky.dark > 0.3 { stars(w, h).opacity((sky.dark - 0.3) / 0.7) }
            }
        }
        .accessibilityHidden(true)
    }

    private func stars(_ w: CGFloat, _ h: CGFloat) -> some View {
        Canvas { ctx, size in
            for i in 0..<70 {
                // A fixed scatter: the golden ratio keeps the points from lining up.
                let a = (Double(i) * 0.6180339887).truncatingRemainder(dividingBy: 1)
                let b = (Double(i) * 0.7548776662 + 0.13).truncatingRemainder(dividingBy: 1)
                let s = (Double(i) * 0.5698402909).truncatingRemainder(dividingBy: 1)
                let r = 0.5 + s * s * 1.0
                let p = CGPoint(x: a * Double(size.width), y: b * b * Double(size.height) * 0.62)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity((0.18 + s * 0.5) * (1 - b * 0.7))))
            }
        }
    }
}
