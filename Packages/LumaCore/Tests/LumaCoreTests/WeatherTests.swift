import XCTest
@testable import LumaCore

/// The weather: what is asked, what is read, and how the scenes look in it.
final class WeatherTests: XCTestCase {
    private let noon = 1_798_804_800.0
    private func answer(_ code: Int, rain: Double = 0, wind: Double = 24) -> Data {
        Data("""
        {"latitude":53.3,"longitude":-6.3,"generationtime_ms":0.1,"utc_offset_seconds":0,"timezone":"Europe/Dublin","timezone_abbreviation":"GMT","elevation":11.0,
        "current_units":{"time":"unixtime","interval":"seconds","temperature_2m":"°C"},
        "current":{"time":1798804800,"interval":900,"temperature_2m":7.4,"apparent_temperature":3.6,"precipitation":\(rain),"snowfall":0.00,"weather_code":\(code),"cloud_cover":88,
        "wind_speed_10m":\(wind),"wind_direction_10m":250,"wind_gusts_10m":41.0},
        "daily_units":{"time":"unixtime"},"daily":{"time":[1798761600],"sunrise":[1798792800],"sunset":[1798820400]}}
        """.utf8)
    }

    func testOnlyARoughSpotLeavesThePhone() throws {
        let url = try XCTUnwrap(WeatherNow.address(latitude: 53.349_805, longitude: -6.260_31)).absoluteString
        XCTAssertTrue(url.hasPrefix("https://api.open-meteo.com/v1/forecast?latitude=53.3&longitude=-6.3&"), url)
        XCTAssertFalse(url.contains("349")); XCTAssertFalse(url.contains("260"))
        XCTAssertNil(WeatherNow.address(latitude: .nan, longitude: 0)); XCTAssertNil(WeatherNow.address(latitude: 91, longitude: 0))
    }

    func testAnAnswerIsRead() throws {
        let w = try XCTUnwrap(WeatherNow.read(answer(61, rain: 0.4), at: noon))
        XCTAssertEqual(w.line, "Light rain, 7°, wind 24 km/h")
        XCTAssertEqual(w.cloud, 0.88, accuracy: 0.001)
        XCTAssertTrue(w.holds(at: noon + 3600)); XCTAssertFalse(w.holds(at: noon + 4 * 3600)); XCTAssertTrue(w.isDue(at: noon + 1300)); XCTAssertFalse(w.isDue(at: noon + 60))
        XCTAssertNil(WeatherNow.read(Data("{\"error\":true,\"reason\":\"no\"}".utf8), at: noon)); XCTAssertNil(WeatherNow.read(Data(), at: noon))
        // With no sun in it the day is still a day.
        let bare = try XCTUnwrap(WeatherNow.read(Data("{\"current\":{\"weather_code\":0,\"temperature_2m\":20}}".utf8), at: noon))
        XCTAssertEqual(bare.night(at: noon), 0)
    }

    /// Set by the workflow to an answer the service has just given, so that the real thing is read as well.
    func testTheServiceStillAnswersTheSameWay() throws {
        guard let path = ProcessInfo.processInfo.environment["LUMA_WEATHER_FILE"], let data = FileManager.default.contents(atPath: path), !data.isEmpty else { throw XCTSkip("no answer to read") }
        let now = Date().timeIntervalSince1970, w = try XCTUnwrap(WeatherNow.read(data, at: now), String(decoding: data.prefix(600), as: UTF8.self))
        print("the weather in Dublin: \(w.line), cloud \(w.cloud), night \(w.night(at: now)), sun \(w.sunrise) to \(w.sunset)")
        XCTAssertTrue((-30...45).contains(w.tempC)); XCTAssertNotEqual(w.title, "Mixed weather")
        XCTAssertGreaterThan(w.sunset - w.sunrise, 6 * 3600); XCTAssertLessThan(abs(w.sunrise - now), 2 * 86_400)
    }

    func testRainSnowFogAndStormLookLikeThemselves() throws {
        func look(_ code: Int) throws -> SkyLook { try XCTUnwrap(WeatherNow.read(answer(code), at: noon)).look(at: noon) }
        XCTAssertEqual(try look(0).rain, 0); XCTAssertFalse(try look(0).isHard)
        XCTAssertLessThan(try look(51).rain, try look(61).rain); XCTAssertLessThan(try look(61).rain, try look(65).rain)
        XCTAssertTrue(try look(65).isHard); XCTAssertTrue(try look(95).storm)
        XCTAssertGreaterThan(try look(73).snow, 0); XCTAssertEqual(try look(73).rain, 0)
        XCTAssertEqual(try look(45).fog, 1)
        XCTAssertGreaterThan(try XCTUnwrap(WeatherNow.read(answer(3, rain: 0.6), at: noon)).look(at: noon).rain, 0, "raining before the code says so")
        for code in -5...120 { let w = try XCTUnwrap(WeatherNow.read(answer(code), at: noon)); XCTAssertFalse(w.title.isEmpty); XCTAssertFalse(w.symbol(night: true).isEmpty) }
    }

    func testTheWindGoesTheWayItReallyGoesAndStaysInBounds() throws {
        let own = SkyLook()
        XCTAssertEqual(own.wind(-0.4), -0.4, "with no weather the scenes keep their own")
        let west = try XCTUnwrap(WeatherNow.read(answer(3), at: noon)).look(at: noon)
        var w = west
        for i in 0..<4000 { let v = west.wind(PaintedWind.at(Double(i) * 0.1)); XCTAssertGreaterThanOrEqual(v, 0); XCTAssertLessThanOrEqual(v, 1) }
        w.way = -1
        XCTAssertLessThan(w.wind(0.5), 0)
        // From the north it changes sides, and never jumps.
        w.way = 0
        var last = w.wind(PaintedWind.at(0))
        for i in 1..<30_000 { let v = w.wind(PaintedWind.at(Double(i) / 60)); XCTAssertLessThan(abs(v - last), 0.12); last = v }
        let calm = try XCTUnwrap(WeatherNow.read(answer(0, wind: 2), at: noon))
        XCTAssertLessThan(calm.look(at: noon).blow, 1.3)
        XCTAssertEqual(west.wind(.nan).isNaN, true)
    }

    func testNightFallsWithTheSunAndComesBackTheNextDay() throws {
        let w = try XCTUnwrap(WeatherNow.read(answer(0), at: noon))
        XCTAssertEqual(w.night(at: noon), 0); XCTAssertEqual(w.night(at: w.sunset + 3600), 1)
        XCTAssertEqual(w.night(at: w.sunset), 0.5, accuracy: 0.01); XCTAssertEqual(w.night(at: w.sunrise), 0.5, accuracy: 0.01)
        XCTAssertEqual(w.night(at: w.sunrise + 86_400 + 7200), 0); XCTAssertEqual(w.night(at: w.sunrise - 7200), 1)
        var last = w.night(at: noon)
        for i in 1..<2880 { let n = w.night(at: noon + Double(i) * 60); XCTAssertTrue((0...1).contains(n)); XCTAssertLessThan(abs(n - last), 0.05); last = n }
    }

    func testNamiSitsOutARainAndShakesItselfDry() {
        var wet = SkyLook(); wet.isReal = true; wet.rain = 0.9
        var life = PetLife(field: .of(.fuel), nature: PetNature(), seed: 11)
        life.sky = wet
        var shaken = 0, under = 0, steps = 0, thin = 0
        for _ in 0..<(60 * 240) {
            life.step(1.0 / 60, hour: 11)
            shaken += life.happened().filter { $0 == .shake }.count
            steps += 1
            if life.field.things.contains(where: { ($0.kind == .tree || $0.kind == .fruitTree) && life.field.hold($0.from).far(life.at) < 22 }) { under += 1 }
            thin = max(thin, life.guests.filter { $0.kind == .flutterer || $0.kind == .bird }.count)
        }
        XCTAssertGreaterThan(shaken, 3)
        XCTAssertGreaterThan(Double(under) / Double(steps), 0.25, "much of it under a tree")
        XCTAssertEqual(thin, 0, "no butterfly is out in it")
    }
}
