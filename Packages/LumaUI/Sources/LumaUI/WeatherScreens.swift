import SwiftUI
import CoreLocation
import LumaCore
import LumaKit
import UIKit

/// The weather where the athlete is, for as long as they want it: looked up at most every twenty minutes while
/// Luma is on screen, for a spot rounded to about ten kilometres, and never kept beyond the weather itself.
@MainActor
final class LumaWeather: NSObject, ObservableObject {
    enum Trouble { case refused, noPlace, noAnswer }

    @Published private(set) var now: WeatherNow?
    @Published private(set) var trouble: Trouble?
    private var isOn = false, isStaged = false, isAsking = false
    private var askedAt = 0.0
    private lazy var places: CLLocationManager = {
        let m = CLLocationManager()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        return m
    }()
    private static let kept = "luma.weather"

    /// The weather, while it is not too old to be it.
    var current: WeatherNow? { now.flatMap { isOn && $0.holds(at: Date().timeIntervalSince1970) ? $0 : nil } }

    /// Turned on or off, or the app is just starting with what was chosen before.
    func follow(_ on: Bool) {
        guard !isStaged else { return }
        isOn = on
        if on {
            if now == nil, let d = UserDefaults.standard.data(forKey: LumaWeather.kept) { now = try? JSONDecoder().decode(WeatherNow.self, from: d) }
        } else {
            now = nil; trouble = nil
            UserDefaults.standard.removeObject(forKey: LumaWeather.kept)
        }
        tick()
    }

    /// Once a minute while on screen: the sun moves, and now and then the weather is asked for again.
    func tick() {
        let t = Date().timeIntervalSince1970
        PaintedAir.look = current?.look(at: t) ?? SkyLook()
        guard isOn, !isStaged, !isAsking, now?.isDue(at: t) ?? true, t - askedAt > 60, UIApplication.shared.applicationState == .active else { return }
        switch places.authorizationStatus {
        case .notDetermined: places.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            askedAt = t; isAsking = true
            places.requestLocation()
        default: trouble = .refused
        }
    }

    private func found(_ latitude: Double, _ longitude: Double) {
        guard isOn, let url = WeatherNow.address(latitude: latitude, longitude: longitude) else { isAsking = false; return }
        Task {
            defer { isAsking = false }
            var ask = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            ask.setValue("application/json", forHTTPHeaderField: "Accept")
            guard let (data, response) = try? await URLSession(configuration: .ephemeral).data(for: ask), (response as? HTTPURLResponse)?.statusCode == 200,
                  let w = WeatherNow.read(data, at: Date().timeIntervalSince1970) else { trouble = .noAnswer; return }
            guard isOn else { return }
            now = w; trouble = nil
            UserDefaults.standard.set(try? JSONEncoder().encode(w), forKey: LumaWeather.kept)
            tick()
        }
    }

    private func lost() { isAsking = false; if current == nil { trouble = .noPlace } }

    private func allowed() {
        trouble = nil; askedAt = 0
        tick()
    }

    /// Weather made up for a picture of the app: "rain", "snow-night". Development only.
    func stage(_ name: String) {
        let t = Date().timeIntervalSince1970, night = name.hasSuffix("-night"), what = name.replacingOccurrences(of: "-night", with: "")
        let codes = ["clear": 0, "cloud": 3, "drizzle": 53, "rain": 65, "snow": 75, "fog": 45, "storm": 95]
        guard let code = codes[what] else { return }
        isStaged = true; isOn = true
        now = WeatherNow(at: t, code: code, tempC: what == "snow" ? -1 : 8, feelsC: 5, cloud: what == "clear" ? 0.05 : 0.95, windKmh: 26, gustKmh: 44, windFrom: 250,
                         sunrise: t - (night ? 14 : 4) * 3600, sunset: t + (night ? -4 : 4) * 3600)
        PaintedAir.look = now?.look(at: t) ?? SkyLook()
    }
}

extension LumaWeather: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let p = locations.last?.coordinate else { return }
        let a = p.latitude, b = p.longitude
        Task { @MainActor in self.found(a, b) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { Task { @MainActor in self.lost() } }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { Task { @MainActor in self.allowed() } }
}

/// The weather at the head of Today. Before it has been turned on it is the way to it.
struct WeatherChip: View {
    @ObservedObject var weather: LumaWeather
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let w = weather.current
        Button { router.sheet = .weather } label: {
            HStack(spacing: 6) {
                Image(systemName: w.map { $0.symbol(night: $0.night(at: Date().timeIntervalSince1970) > 0.5) } ?? "cloud.sun.fill")
                    .symbolRenderingMode(.hierarchical).font(.system(size: 14, weight: .semibold)).foregroundStyle(w == nil ? Luma.mist : Luma.volt)
                if let w { Text(w.degrees).font(LumaFont.numeral(15, .semibold)).foregroundStyle(Luma.frost) }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: Luma.radiusControl, style: .continuous).fill(Luma.night))
            .overlay(RoundedRectangle(cornerRadius: Luma.radiusControl, style: .continuous).strokeBorder(Luma.volt.opacity(0.7), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(w.map { "Weather: \($0.line)" } ?? "Live weather")
    }
}

struct WeatherSheet: View {
    @EnvironmentObject private var env: LumaEnv

    var body: some View {
        LumaSheet(title: "Weather") { WeatherPanel(weather: env.weather) }
    }
}

private struct WeatherPanel: View {
    @ObservedObject var weather: LumaWeather
    @EnvironmentObject private var env: LumaEnv

    var body: some View {
        if let w = weather.current {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: w.symbol(night: w.night(at: Date().timeIntervalSince1970) > 0.5)).symbolRenderingMode(.hierarchical)
                    .font(.system(size: 44, weight: .semibold)).foregroundStyle(Luma.volt).frame(width: 64)
                VStack(alignment: .leading, spacing: 0) {
                    Text(w.degrees).font(LumaFont.numeral(54, .semibold)).foregroundStyle(Luma.frost)
                    Text(w.title).font(LumaFont.heading(18)).foregroundStyle(Luma.mist)
                }
                Spacer()
            }
            StatGrid {
                StatCell(label: "Feels like", value: "\(LNum.int(w.feelsC.rounded()))", unit: "°C", note: "Sky \(LNum.int((w.cloud * 100).rounded()))% covered")
                StatCell(label: "Wind", value: "\(LNum.int(w.windKmh.rounded()))", unit: "km/h", note: "Gusts \(LNum.int(w.gustKmh.rounded()))")
            }
            LumaNote("Where you are, at \(LumaText.time(w.at)).")
        }
        LumaGroup {
            Toggle(isOn: Binding(get: { env.extras.weather }, set: { on in
                env.extras.weather = on
                weather.follow(on)
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The pictures follow the weather").font(LumaFont.body(15, .medium)).foregroundStyle(Luma.frost)
                    Text("Rain, snow, mist, storms, the wind and nightfall where you are, in every scene. Nami notices too.")
                        .font(LumaFont.body(12.5)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Luma.volt)
            .padding(.vertical, 11).padding(.horizontal, 16)
        }
        if env.extras.weather, let trouble = weather.trouble {
            LumaCard(tint: Luma.amber.opacity(0.4)) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(words(trouble)).font(LumaFont.body(14)).foregroundStyle(Luma.frost).fixedSize(horizontal: false, vertical: true)
                    if trouble == .refused, let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open iPhone settings", destination: url).font(LumaFont.body(14, .semibold)).foregroundStyle(Luma.volt)
                    }
                }
            }
        }
        LumaNote("Luma sends the weather service your area, rounded to about 10 km, and nothing else. It asks at most every 20 minutes, only while Luma is open, and does not keep where you were.")
        if let url = URL(string: "https://open-meteo.com/") {
            Link("Weather data by Open-Meteo.com", destination: url).font(LumaFont.body(13, .medium)).foregroundStyle(Luma.sky)
        }
    }

    private func words(_ t: LumaWeather.Trouble) -> String {
        switch t {
        case .refused: return "Luma may not use your location. Allow it while using the app, and the weather appears."
        case .noPlace: return "Your iPhone could not say where it is. Luma tries again in a minute."
        case .noAnswer: return "The weather service did not answer. Luma tries again in a minute."
        }
    }
}
