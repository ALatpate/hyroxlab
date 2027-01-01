import Foundation

// The weather where the athlete is, for the painted scenes: asked of Open-Meteo for a spot rounded to about
// ten kilometres, and turned into how the picture looks.

public struct WeatherNow: Codable, Equatable, Sendable {
    /// When it was asked for, in seconds since 1970.
    public var at: Double
    /// The World Meteorological Organization's code for it.
    public var code: Int
    public var tempC: Double, feelsC: Double
    /// How much of the sky is covered, 0 to 1.
    public var cloud: Double
    /// What came down in the last quarter of an hour.
    public var rainMm: Double, snowCm: Double
    public var windKmh: Double, gustKmh: Double
    /// Where the wind comes from, in degrees: 270 is the west.
    public var windFrom: Double
    public var sunrise: Double, sunset: Double

    public init(at: Double, code: Int, tempC: Double, feelsC: Double, cloud: Double, rainMm: Double = 0, snowCm: Double = 0, windKmh: Double, gustKmh: Double,
                windFrom: Double, sunrise: Double, sunset: Double) {
        self.at = at; self.code = code; self.tempC = tempC; self.feelsC = feelsC; self.cloud = cloud; self.rainMm = rainMm; self.snowCm = snowCm
        self.windKmh = windKmh; self.gustKmh = gustKmh; self.windFrom = windFrom; self.sunrise = sunrise; self.sunset = sunset
    }

    /// Old weather is no weather: after three hours the scenes go back to their own.
    public func holds(at now: Double) -> Bool { now >= at - 60 && now - at < 3 * 3600 }
    public func isDue(at now: Double) -> Bool { now - at > 20 * 60 || now < at - 60 }

    // MARK: Asking for it

    /// A spot as it leaves the phone: to one decimal place, which is about ten kilometres.
    public static func rough(_ degrees: Double) -> Double { (degrees * 10).rounded() / 10 }

    public static func address(latitude: Double, longitude: Double) -> URL? {
        guard latitude.isFinite, longitude.isFinite, abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        c?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.1f", rough(latitude))),
            URLQueryItem(name: "longitude", value: String(format: "%.1f", rough(longitude))),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,precipitation,snowfall,weather_code,cloud_cover,wind_speed_10m,wind_direction_10m,wind_gusts_10m"),
            URLQueryItem(name: "daily", value: "sunrise,sunset"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return c?.url
    }

    /// Reads the answer. Nil when it does not say what the weather is.
    public static func read(_ data: Data, at now: Double) -> WeatherNow? {
        guard let j = try? JSONDecoder().decode(JSONValue.self, from: data), let c = j["current"],
              let code = c["weather_code"]?.int, let temp = c["temperature_2m"]?.number else { return nil }
        func n(_ key: String, _ otherwise: Double = 0) -> Double { c[key]?.number.flatMap { $0.isFinite ? $0 : nil } ?? otherwise }
        let wind = n("wind_speed_10m")
        // With no sun given the day runs from six to six.
        let noon = (now / 86_400).rounded(.down) * 86_400 + 43_200
        let rise = j["daily"]?["sunrise"]?.array?.first?.number ?? noon - 21_600, set = j["daily"]?["sunset"]?.array?.first?.number ?? noon + 21_600
        return WeatherNow(at: now, code: code, tempC: temp, feelsC: n("apparent_temperature", temp), cloud: LStat.clamp(n("cloud_cover", 40) / 100, 0, 1), rainMm: max(0, n("precipitation")),
                          snowCm: max(0, n("snowfall")), windKmh: max(0, wind), gustKmh: max(wind, n("wind_gusts_10m")), windFrom: n("wind_direction_10m", 270), sunrise: rise, sunset: set)
    }

    // MARK: In words

    public var title: String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Some cloud"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57, 66, 67: return "Freezing rain"
        case 61, 80: return "Light rain"
        case 63, 81: return "Rain"
        case 65, 82: return "Heavy rain"
        case 71, 77, 85: return "Light snow"
        case 73: return "Snow"
        case 75, 86: return "Heavy snow"
        case 95, 96, 99: return "Thunderstorm"
        default: return "Mixed weather"
        }
    }

    public var degrees: String { "\(LNum.int(tempC.rounded()))°" }

    /// "Light rain, 7°, wind 24 km/h".
    public var line: String { "\(title), \(degrees), wind \(LNum.int(windKmh.rounded())) km/h" }

    public func symbol(night: Bool) -> String {
        switch code {
        case 0, 1: return night ? "moon.stars.fill" : "sun.max.fill"
        case 2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55: return "cloud.drizzle.fill"
        case 56, 57, 66, 67: return "cloud.sleet.fill"
        case 65, 82: return "cloud.heavyrain.fill"
        case 61, 63, 80, 81: return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    /// 0 by day to 1 by night, changing over the half-hour either side of sunrise and sunset.
    public func night(at now: Double) -> Double {
        let day = 86_400.0, long = sunset - sunrise
        // Where the sun does not set, or does not rise.
        guard long > 0, long < day else { return long >= day ? 0 : 1 }
        var since = (now - sunrise).truncatingRemainder(dividingBy: day)
        if since < 0 { since += day }
        // Seconds into the day, or out of it: below 0 is night.
        let inside = since < long ? min(since, long - since) : -min(since - long, day - since)
        let k = LStat.clamp(0.5 - inside / 3600, 0, 1)
        return k * k * (3 - 2 * k)
    }

    /// How the scenes look in it.
    public func look(at now: Double) -> SkyLook {
        var s = SkyLook()
        s.isReal = true
        s.cover = cloud
        s.night = night(at: now)
        switch code {
        case 51: s.rain = 0.18
        case 53: s.rain = 0.26
        case 55: s.rain = 0.36
        case 56, 66: s.rain = 0.40
        case 57, 67: s.rain = 0.62
        case 61, 80: s.rain = 0.45
        case 63, 81: s.rain = 0.70
        case 65, 82: s.rain = 1
        case 71, 77: s.snow = 0.38
        case 73, 85: s.snow = 0.66
        case 75, 86: s.snow = 1
        case 95: s.rain = 0.80; s.storm = true
        case 96, 99: s.rain = 1; s.storm = true
        case 45, 48: s.fog = 1
        default: break
        }
        // It can be raining under a code that does not say so yet.
        if s.rain == 0, s.snow == 0 {
            if snowCm > 0 { s.snow = min(1, 0.3 + snowCm) } else if rainMm > 0.05 { s.rain = min(0.7, 0.15 + rainMm * 0.5) }
        }
        if s.rain > 0 || s.snow > 0 { s.cover = max(s.cover, 0.75) }
        let hard = max(windKmh, gustKmh * 0.6)
        s.blow = LStat.clamp(0.35 + hard / 20 * 0.65, 0.35, 1.5)
        s.steady = LStat.clamp((windKmh - 18) / 60, 0, 0.4)
        s.way = -sin(windFrom * .pi / 180)
        return s
    }
}

/// How a scene looks: its own weather, or the real one.
public struct SkyLook: Equatable, Sendable {
    public var isReal = false
    /// How much of the sky is covered. The scenes' own sky has a few clouds in it.
    public var cover = 0.35
    public var rain = 0.0, snow = 0.0, fog = 0.0
    public var storm = false
    /// How hard the wind blows next to the scenes' own, and how much of it never lets up.
    public var blow = 1.0, steady = 0.0
    /// Which way it goes: 1 to the right, which is east, -1 to the left.
    public var way = 0.0
    public var night = 0.0

    public init() {}

    /// The scenes' own wind, made into this one.
    public func wind(_ own: Double) -> Double {
        guard isReal, own.isFinite else { return own }
        // From the north or the south it goes either way, as it does by itself.
        let side = abs(way) < 0.25 ? tanh(own * 9) : way > 0 ? 1 : -1
        return LStat.clamp(side * (abs(own) * blow + steady), -1, 1)
    }

    /// Weather that someone small would rather sit out.
    public var isHard: Bool { rain > 0.3 || storm || snow > 0.85 }
    /// Nothing with thin wings is out in it.
    public var keepsWingsHome: Bool { rain > 0.1 || snow > 0.1 || storm || blow > 1.25 }
}
