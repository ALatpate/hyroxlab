import SwiftUI

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Luma's colour tokens: the pigments of the painted world. The ground is the navy of a printed sea; cards
/// are flat, a little lighter, with a hairline of gold. Gold (`volt`) is what can be pressed or is
/// switched on, and the light in the lantern. Vermilion marks the chosen tab, as a printer's seal does.
public enum Luma {
    // The ground
    public static let night = Color(hex: 0x08193A)
    public static let deep = Color(hex: 0x0C2348)
    public static let slate = Color(hex: 0x16386B)
    /// A raised control.
    public static let raised = Color(hex: 0x1D4478)
    /// What cards are cut from.
    public static let card = Color(hex: 0x113060)
    /// The dark inside a control, or behind something that floats.
    public static let glass = Color(hex: 0x050F26)
    public static let line = Color(hex: 0xFBF6E6, opacity: 0.12)
    public static let lineStrong = Color(hex: 0xE6B852, opacity: 0.45)

    // Text
    public static let frost = Color(hex: 0xFBF6E6)
    public static let mist = Color(hex: 0xC2D1E6)
    public static let smoke = Color(hex: 0x97ABC9)
    /// Text on gold.
    public static let ink = Color(hex: 0x14263F)

    // Pigments
    public static let volt = Color(hex: 0xE6B852)
    public static let seal = Color(hex: 0xB5382A)
    public static let ember = Color(hex: 0xE9894A)
    public static let coral = Color(hex: 0xF0705A)
    public static let dusk = Color(hex: 0x8FA8EC)
    public static let sky = Color(hex: 0x7FBCE0)
    public static let aqua = Color(hex: 0x62C4AC)
    public static let amber = Color(hex: 0xF29B45)
    public static let mint = Color(hex: 0x93C76B)

    /// Recovery reads red / gold / green at the same cut-offs everywhere it appears.
    public static func recovery(_ score: Double?) -> Color {
        guard let s = score else { return smoke }
        return s >= 67 ? mint : (s >= 34 ? volt : coral)
    }

    /// Heart-rate zones 1…5.
    public static func zone(_ z: Int) -> Color {
        switch z {
        case 1: return Color(hex: 0x97ABC9)
        case 2: return sky
        case 3: return mint
        case 4: return volt
        default: return coral
        }
    }

    public static let radiusCard: CGFloat = 10
    public static let radiusControl: CGFloat = 8
    public static let gutter: CGFloat = 20
}

/// A metric family and its light.
public enum LumaTone: String, CaseIterable, Sendable {
    case recovery, strain, sleep, heart, hrv, stress, fuel, run, neutral

    public var color: Color {
        switch self {
        case .recovery, .run: return Luma.volt
        case .strain: return Luma.ember
        case .sleep: return Luma.dusk
        case .heart: return Luma.coral
        case .hrv: return Luma.aqua
        case .stress: return Luma.amber
        case .fuel: return Luma.mint
        case .neutral: return Luma.frost
        }
    }

    /// The second stop of the tone's gradient.
    public var partner: Color {
        switch self {
        case .recovery, .run: return Luma.mint
        case .strain: return Luma.coral
        case .sleep: return Luma.sky
        case .heart: return Luma.ember
        case .hrv: return Luma.sky
        case .stress: return Luma.ember
        case .fuel: return Luma.aqua
        case .neutral: return Luma.mist
        }
    }

    public var gradient: LinearGradient {
        LinearGradient(colors: [color, partner], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Type roles. Titles and large figures are lettered in Federo, a face drawn after one of 1909; smaller
/// figures are set in Luma Sans, a narrow cut of Mona Sans; labels and running
/// text stay in the system face. The factors keep a line as wide as the layouts were drawn for.
public enum LumaFont {
    public static func numeral(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        // The large figures are lettered; the small ones keep the narrow face, whose digits line up.
        size >= 36 ? LumaType.lettered(size * 0.9) : LumaType.condensed(size * 0.92, weight).monospacedDigit()
    }
    public static func title(_ size: CGFloat = 30) -> Font {
        LumaType.lettered(size * 1.12 * LumaType.headingScale)
    }
    public static func heading(_ size: CGFloat = 16) -> Font {
        LumaType.lettered(size * 1.17 * LumaType.headingScale)
    }
    public static func label(_ size: CGFloat = 11) -> Font {
        Font.system(size: size * LumaType.textScale, weight: .medium)
    }
    public static func body(_ size: CGFloat = 15, _ weight: Font.Weight = .regular) -> Font {
        Font.system(size: size * LumaType.textScale, weight: weight)
    }
}
