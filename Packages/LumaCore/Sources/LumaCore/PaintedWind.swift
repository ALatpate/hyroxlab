import CLumaEngine
import Foundation

/// The wind in the painted scenes: one wind for everything in them, so that a gust bends the grass, then
/// the tree beside it, then the fur of whoever is standing there. It has nothing to do with the weather.
public enum PaintedWind {
    /// How hard it blows at a moment, `x` across a picture 390 wide: above 0 to the right, below 0 to the
    /// left, and never beyond 1 either way.
    public static func at(_ t: Double, x: Double = 195) -> Double {
        guard t.isFinite, x.isFinite else { return 0 }
        if let a = LumaEngine.one({ luma_wind(t, x) }) { return a }
        // It goes round slowly, about once in two minutes.
        let way = tanh(3 * sin(t * 0.043 + 0.9))
        // What reaches one side reaches the other a couple of seconds later.
        let s = t - way * x / 170 + 40
        let breeze = 0.20 + 0.08 * sin(s * 0.53) + 0.05 * sin(s * 1.31 + 2)
        // Gusts: up quickly, and dying away.
        let turn = s / 11, n = turn.rounded(.down), p = turn - n
        let rise = p < 0.14 ? p / 0.14 : 1, gust = rise * rise * (3 - 2 * rise) * exp(-max(0, p - 0.14) * 5)
        let size = 0.35 + 0.65 * abs(sin(n * 12.9898 + 4.1))
        let flutter = 0.10 * gust * sin(s * 5.3)
        return min(1, max(-1, way * (breeze + 0.72 * gust * size + flutter)))
    }
}
