import CLumaCreatures
import Foundation

// The grass on the painted hills. `Tools/luma_creatures/meadow.py` sows it, blade by blade, in the colours of the
// paint under it; `CLumaCreatures` bends and draws it. This is the way to that.

/// Something that goes through the grass: an animal, or a finger.
public struct MeadowTread: Equatable, Sendable {
    public var at: PetSpot
    /// How far it reaches to each side, and up and down the picture.
    public var wide: Double, deep: Double
    /// How fast it goes across, and how hard it presses, 0 to 1.
    public var across: Double, weight: Double
    public init(at: PetSpot, wide: Double, deep: Double, across: Double = 0, weight: Double = 1) {
        self.at = at; self.wide = wide; self.deep = deep; self.across = across; self.weight = weight
    }
}

/// The grass of one scene. Used from one thread at a time.
public final class Meadow: @unchecked Sendable {
    private let raw: OpaquePointer
    /// Where its first and its last blade stand, down the picture, and how tall the tallest is.
    public let top: Double, bottom: Double, tall: Double

    /// Nil when it is not a meadow.
    public init?(_ data: Data) {
        guard let read = data.withUnsafeBytes({ lc_grass_read($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }) else { return nil }
        raw = read
        var a: Float = 0, b: Float = 0, c: Float = 0
        lc_grass_span(read, &a, &b, &c)
        top = Double(a); bottom = Double(b); tall = Double(c)
    }

    deinit { lc_grass_free(raw) }

    var count: Int { Int(lc_grass_count(raw)) }

    /// `wind` is the wind at evenly spaced places from left to right. `t`, `flow` and `blow` are what the land is
    /// lit by: seconds, how far the wind has travelled, and the wind in the middle.
    public func step(_ dt: Double, wind: [Double], treads: [MeadowTread], t: Double, flow: Double, blow: Double) {
        let w = wind.map { Float($0) }
        let f = treads.map { lc_tread(x: Float($0.at.x), y: Float($0.at.y), wide: Float($0.wide), deep: Float($0.deep), vx: Float($0.across), weight: Float($0.weight)) }
        w.withUnsafeBufferPointer { w in
            f.withUnsafeBufferPointer { f in
                var now = lc_weather(wind: w.baseAddress, winds: Int32(w.count), treads: f.baseAddress, count: Int32(f.count), t: Float(t), flow: Float(flow), blow: Float(blow))
                lc_grass_step(raw, &now, Float(dt))
            }
        }
    }

    /// The blades that stand from `from` down to `to`, in a picture `wide` by `high` pixels, `scale` of them to one of
    /// the scene's, with its upper edge at `top`. RGBA with alpha multiplied in and the top row first.
    public func drawn(wide: Int, high: Int, scale: Double, top: Double, from: Double, to: Double) -> [UInt8] {
        guard wide > 0, high > 0, wide <= 4096, high <= 4096 else { return [] }
        return [UInt8](unsafeUninitializedCapacity: wide * high * 4) { b, n in
            lc_grass_draw(raw, b.baseAddress, Int32(wide), Int32(high), Float(scale), Float(top), Float(from), Float(to))
            n = wide * high * 4
        }
    }

    /// Where a blade stands, how far it leans from its usual, and how flat it lies.
    func blade(_ i: Int) -> (at: PetSpot, lean: Double, flat: Double) {
        var x: Float = 0, y: Float = 0, a: Float = 0, p: Float = 0
        lc_grass_blade(raw, Int32(i), &x, &y, &a, &p)
        return (PetSpot(Double(x), Double(y)), Double(a), Double(p))
    }
}
