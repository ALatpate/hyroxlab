import CLumaCreatures
import Foundation

// The animals of the painted scenes in the round. A body is made by `Tools/luma_creatures`; how it moves and
// is drawn is `CLumaCreatures`; what it wants to do is `PetLife`. This is the way from one to the others.

/// One kind of animal: its body and its painted skin, shared by every animal of that kind.
public final class CreatureModel: @unchecked Sendable {
    fileprivate let raw: OpaquePointer
    /// How tall it stands, and how far its picture reaches from the middle of its feet, in its own lengths.
    public let tall: Double, reach: Double

    /// Nil when it is not a body. `skin` is RGBA, `wide` by `wide`.
    public init?(body: Data, skin: [UInt8], wide: Int) {
        guard wide > 0, skin.count == wide * wide * 4 else { return nil }
        let read = body.withUnsafeBytes { b in skin.withUnsafeBufferPointer { s in lc_model_read(b.bindMemory(to: UInt8.self).baseAddress, b.count, s.baseAddress, Int32(wide)) } }
        guard let read else { return nil }
        raw = read
        tall = Double(lc_model_tall(read)); reach = Double(lc_model_reach(read))
    }

    deinit { lc_model_free(raw) }
}

/// What an animal is about, for one step.
public struct CreatureDrive: Equatable, Sendable {
    /// The same order as in `luma_creatures.h`.
    public enum Act: Int32, CaseIterable, Sendable { case stand, sit, sleep, wave, stretch, lift, drink, glad, hug, shake, held, fall, peck, fly, sniff, beg }
    public var act = Act.stand
    /// The way it faces: 0 is towards the reader, a quarter turn to the right.
    public var heading = 0.0
    /// Ground covered since the last step, in its own lengths: to the right, and towards the reader.
    public var across = 0.0, near = 0.0
    /// How far off the ground, and how fast that is changing.
    public var high = 0.0, rising = 0.0
    public var pace = 0.5
    /// Where what it looks at is, from its feet: right, up, towards the reader.
    public var sight: (x: Double, up: Double, z: Double)?
    public var wind = 0.0, afloat = 0.0, happy = 0.0
    public init() {}

    public static func == (a: CreatureDrive, b: CreatureDrive) -> Bool {
        a.act == b.act && a.heading == b.heading && a.across == b.across && a.near == b.near && a.high == b.high && a.rising == b.rising && a.pace == b.pace
            && a.wind == b.wind && a.afloat == b.afloat && a.happy == b.happy && a.sight?.x == b.sight?.x && a.sight?.up == b.sight?.up && a.sight?.z == b.sight?.z
    }

    fileprivate var raw: lc_drive {
        lc_drive(dx: Float(across), dz: Float(near), yaw: Float(heading), high: Float(high), vh: Float(rising), act: act.rawValue, pace: Float(pace), looks: sight == nil ? 0 : 1,
                 lx: Float(sight?.x ?? 0), ly: Float(sight?.up ?? 0), lz: Float(sight?.z ?? 0), wind: Float(wind), wet: Float(afloat), happy: Float(happy))
    }
}

/// One animal. Used from one thread at a time.
public final class Creature: @unchecked Sendable {
    public let model: CreatureModel
    private let raw: OpaquePointer

    public init?(_ model: CreatureModel, seed: UInt32) {
        guard let made = lc_pet_new(model.raw, seed) else { return nil }
        self.model = model
        raw = made
    }

    deinit { lc_pet_free(raw) }

    public func step(_ drive: CreatureDrive, _ dt: Double) {
        var d = drive.raw
        lc_step(raw, &d, Float(dt))
    }

    /// Its picture, `side` by `side`, RGBA with alpha multiplied in and the top row first. The middle of its feet
    /// is at `x`, `y` from the top left, and one of its own lengths is `scale` pixels.
    public func drawn(side: Int, x: Double, y: Double, scale: Double, dusk: Double = 0) -> [UInt8] {
        guard side > 0, side <= 1024 else { return [] }
        return [UInt8](unsafeUninitializedCapacity: side * side * 4) { b, count in
            lc_draw(raw, b.baseAddress, Int32(side), Float(x), Float(y), Float(scale), Float(dusk))
            count = side * side * 4
        }
    }

    /// Where a foot is over the ground, and whether it is down. Nil when it has no such foot.
    func foot(_ i: Int) -> (x: Double, y: Double, z: Double, isDown: Bool)? {
        var x: Float = 0, y: Float = 0, z: Float = 0, down: Int32 = 0
        return lc_foot(raw, Int32(i), &x, &y, &z, &down) != 0 ? (Double(x), Double(y), Double(z), down != 0) : nil
    }
}
