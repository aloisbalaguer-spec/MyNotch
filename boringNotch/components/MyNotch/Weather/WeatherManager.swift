//
//  WeatherManager.swift
//  MyNotch
//
//  Météo Open-Meteo (gratuite, sans compte, données CC BY 4.0). Rien n'est envoyé tant qu'un
//  lieu n'est pas choisi ; la position est arrondie à environ 1 km avant l'envoi.
//

import CoreLocation
import Defaults
import Foundation
import SwiftUI
import os

struct WeatherPlace: Codable, Hashable, Defaults.Serializable {
    /// Vide pour la position actuelle.
    let name: String
    let latitude: Double
    let longitude: Double
}

enum WeatherUnit: String, CaseIterable, Identifiable, Defaults.Serializable {
    case celsius, fahrenheit

    var id: String { rawValue }
    var label: LocalizedStringKey { self == .celsius ? "°C" : "°F" }

    func format(_ celsius: Double) -> String {
        "\(Int((self == .celsius ? celsius : celsius * 9 / 5 + 32).rounded()))°"
    }
}

extension Defaults.Keys {
    static let showWeather = Key<Bool>("showWeather", default: true)
    static let weatherPlace = Key<WeatherPlace?>("weatherPlace", default: nil)
    static let weatherFollowsLocation = Key<Bool>("weatherFollowsLocation", default: false)
    static let weatherUnit = Key<WeatherUnit>("weatherUnit", default: .celsius)
    /// Ciel animé derrière l'onglet ; sinon ses couleurs seules.
    static let livingSky = Key<Bool>("livingSky", default: true)
    static let showMinMax = Key<Bool>("showMinMax", default: true)
    static let showFeelsLike = Key<Bool>("showFeelsLike", default: true)
    static let showRain = Key<Bool>("showRain", default: false)
    static let showWind = Key<Bool>("showWind", default: false)
    static let showWeatherPlace = Key<Bool>("showWeatherPlace", default: true)
}

// MARK: - Données

struct WeatherReport: Equatable {
    struct Hour: Equatable { let date: Date, temperature: Double, sky: Sky, rain: Int }
    struct Day: Equatable {
        let date: Date, low: Double, high: Double, sky: Sky
        var sunrise: Date?, sunset: Date?
    }
    /// Pluie attendue, par quart d'heure.
    struct Quarter: Equatable { let date: Date, rain: Double }

    /// Code météo de l'OMM.
    struct Sky: Equatable {
        let code: Int
        let isDay: Bool

        var symbol: String {
            switch code {
            case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
            case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
            case 45, 48: return "cloud.fog.fill"
            case 51...57: return "cloud.drizzle.fill"
            case 61...67, 80...82: return "cloud.rain.fill"
            case 71...77, 85, 86: return "cloud.snow.fill"
            case 95...99: return "cloud.bolt.rain.fill"
            default: return "cloud.fill"
            }
        }

        var label: LocalizedStringKey {
            switch code {
            case 0: return "Clear sky"
            case 1, 2: return "Partly cloudy"
            case 45, 48: return "Fog"
            case 51...57: return "Drizzle"
            case 61...67, 80...82: return "Rain"
            case 71...77, 85, 86: return "Snow"
            case 95...99: return "Thunderstorm"
            default: return "Cloudy"
            }
        }
    }

    let date: Date
    let temperature: Double
    let feelsLike: Double
    let wind: Double
    let sky: Sky
    let hours: [Hour]
    let days: [Day]
    var quarters: [Quarter] = []

    var today: Day? { days.first }

    /// Température entre deux heures connues.
    func temperature(at date: Date) -> Double {
        interpolate(date) { $0.temperature } ?? temperature
    }

    /// Risque de pluie entre deux heures, de 0 à 100.
    func rainRisk(at date: Date) -> Double { interpolate(date) { Double($0.rain) } ?? 0 }

    func hour(at date: Date) -> Hour? { hours.last { $0.date <= date } ?? hours.first }

    /// Le ciel de maintenant vient de la mesure, les suivants des prévisions.
    func sky(at date: Date) -> Sky { date.timeIntervalSince(self.date) < 1800 ? sky : hour(at: date)?.sky ?? sky }

    private func interpolate(_ date: Date, _ value: (Hour) -> Double) -> Double? {
        guard let next = hours.firstIndex(where: { $0.date > date }) else { return hours.last.map(value) }
        guard next > 0 else { return hours.first.map(value) }
        let a = hours[next - 1], b = hours[next]
        let t = date.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
        return value(a) + (value(b) - value(a)) * t
    }

    static let wetQuarter = 0.1

    /// Minutes avant la pluie si elle arrive dans l'heure ; nil s'il pleut déjà.
    func rainStarts(after now: Date) -> Int? {
        guard let current = quarters.last(where: { $0.date <= now }), current.rain < Self.wetQuarter,
            let wet = quarters.first(where: { $0.date > now && $0.rain >= Self.wetQuarter })
        else { return nil }
        let minutes = wet.date.timeIntervalSince(now) / 60
        return minutes <= 60 ? max(5, Int((minutes / 5).rounded()) * 5) : nil
    }

    /// Risque de pluie de l'heure en cours.
    func rain(at now: Date = Date()) -> Int? { hours.last { $0.date <= now }?.rain ?? hours.first?.rain }
}

/// Réponse d'Open-Meteo ; le service peut laisser des trous dans ses listes.
private struct ForecastResponse: Decodable {
    struct Current: Decodable {
        let time: TimeInterval, temperature_2m: Double, apparent_temperature: Double
        let weather_code: Int, wind_speed_10m: Double, is_day: Int
    }
    struct Hourly: Decodable {
        let time: [TimeInterval], temperature_2m: [Double?], weather_code: [Int?]
        let precipitation_probability: [Int?], is_day: [Int?]
    }
    struct Daily: Decodable {
        let time: [TimeInterval], weather_code: [Int?]
        let temperature_2m_max: [Double?], temperature_2m_min: [Double?]
        let sunrise: [TimeInterval?]?, sunset: [TimeInterval?]?
    }
    struct Quarterly: Decodable { let time: [TimeInterval], precipitation: [Double?] }
    let current: Current, hourly: Hourly, daily: Daily, minutely_15: Quarterly?
}

extension WeatherReport {
    init(json: Data) throws {
        let response = try JSONDecoder().decode(ForecastResponse.self, from: json)
        let now = response.current, hourly = response.hourly, daily = response.daily
        func value<T>(_ list: [T?], _ index: Int) -> T? { list.indices.contains(index) ? list[index] : nil }

        date = Date(timeIntervalSince1970: now.time)
        temperature = now.temperature_2m
        feelsLike = now.apparent_temperature
        wind = now.wind_speed_10m
        sky = Sky(code: now.weather_code, isDay: now.is_day == 1)
        hours = hourly.time.indices.compactMap { index in
            guard let temperature = value(hourly.temperature_2m, index),
                let code = value(hourly.weather_code, index)
            else { return nil }
            return Hour(
                date: Date(timeIntervalSince1970: hourly.time[index]), temperature: temperature,
                sky: Sky(code: code, isDay: value(hourly.is_day, index) != 0),
                rain: value(hourly.precipitation_probability, index) ?? 0)
        }
        days = daily.time.indices.compactMap { index in
            guard let low = value(daily.temperature_2m_min, index),
                let high = value(daily.temperature_2m_max, index),
                let code = value(daily.weather_code, index)
            else { return nil }
            return Day(
                date: Date(timeIntervalSince1970: daily.time[index]), low: low, high: high,
                sky: Sky(code: code, isDay: true),
                sunrise: value(daily.sunrise ?? [], index).map(Date.init(timeIntervalSince1970:)),
                sunset: value(daily.sunset ?? [], index).map(Date.init(timeIntervalSince1970:)))
        }
        let quarterly = response.minutely_15
        quarters = (quarterly?.time ?? []).enumerated().map { index, time in
            Quarter(
                date: Date(timeIntervalSince1970: time), rain: value(quarterly?.precipitation ?? [], index) ?? 0)
        }
    }

    /// Exemple montré dans l'aperçu des réglages tant qu'aucun lieu n'est choisi.
    static var sample: WeatherReport {
        let now = Date(), codes = [2, 1, 3, 61, 0, 2]
        let hours: [Hour] = (0..<30).map { index in
            let date = now.addingTimeInterval(TimeInterval(index * 3600))
            let hour = Calendar.current.component(.hour, from: date)
            return Hour(
                date: date, temperature: 9 - 4 * cos(Double(hour - 3) / 24 * 2 * .pi),
                sky: Sky(code: (9...14).contains(index) ? 61 : 2, isDay: (8..<18).contains(hour)),
                rain: (9...14).contains(index) ? 70 : 10)
        }
        let days: [Day] = codes.indices.map { index in
            let date = now.addingTimeInterval(TimeInterval(index * 86_400))
            return Day(
                date: date, low: Double(4 + index % 3), high: Double(11 - index % 4),
                sky: Sky(code: codes[index], isDay: true))
        }
        return WeatherReport(
            date: now, temperature: 9, feelsLike: 7, wind: 14, sky: Sky(code: 2, isDay: true),
            hours: hours, days: days)
    }
}

// MARK: - Service

@MainActor
@Observable
final class WeatherManager {
    static let shared = WeatherManager()

    enum Problem { case unreachable, locationDenied }

    private(set) var report: WeatherReport?
    private(set) var problem: Problem?
    private(set) var isLoading = false
    /// Minutes avant la pluie, tenues à jour pour l'encoche fermée.
    private(set) var rainMinutes: Int?

    private static let refreshInterval: TimeInterval = 20 * 60
    /// Au-delà, une vieille météo induirait en erreur : on ne l'affiche plus.
    private static let maximumAge: TimeInterval = 3 * 3600
    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var attemptedAt = Date.distantPast
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let locator = Locator()
    @ObservationIgnored private let locate: (() async throws -> CLLocationCoordinate2D)?
    @ObservationIgnored private var isLocating = false
    @ObservationIgnored private let logger = Logger(subsystem: bundleIdentifier, category: "météo")
    @ObservationIgnored private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }()

    /// `locate` : fausse position pour les contrôles.
    init(locate: (() async throws -> CLLocationCoordinate2D)? = nil) { self.locate = locate }

    var hasPlace: Bool { Defaults[.weatherPlace] != nil }

    private var isNeeded: Bool {
        (hasPlace || Defaults[.weatherFollowsLocation])
            && (Defaults[.showWeather]
                || [Defaults[.closedLeftSlot], Defaults[.closedRightSlot]].contains(.weather))
    }

    func start() {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshIfNeeded()
                self?.updateRain()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    #if DEBUG
    func useSample() { report = .sample }
    #endif

    private func updateRain() {
        let minutes = report?.rainStarts(after: Date())
        if minutes != rainMinutes { rainMinutes = minutes }
    }

    func refreshIfNeeded() async {
        if Date().timeIntervalSince(loadedAt) > Self.maximumAge { report = nil }
        // Après un échec, le prochain essai attend une minute.
        guard isNeeded, Date().timeIntervalSince(loadedAt) > Self.refreshInterval,
            Date().timeIntervalSince(attemptedAt) > 60
        else { return }
        await refresh()
    }

    /// La dernière position connue sert tout de suite ; la nouvelle arrive derrière, si macOS répond.
    func refresh(waitsForLocation: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        attemptedAt = Date()
        defer { isLoading = false }
        if Defaults[.weatherFollowsLocation] {
            if waitsForLocation || !hasPlace {
                await updateLocation()
            } else {
                Task { await followLocation() }
            }
        }
        await load()
    }

    private func followLocation() async {
        let before = Defaults[.weatherPlace]
        await updateLocation()
        // Un chargement en cours reprend lui-même le nouveau lieu.
        guard Defaults[.weatherPlace] != before, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        await load()
    }

    private func load() async {
        while let place = Defaults[.weatherPlace] {
            do {
                let json = try await fetch(Self.forecastURL(for: place))
                let loaded = try WeatherReport(json: json)
                // Le lieu a pu changer pendant le chargement.
                guard place == Defaults[.weatherPlace] else { continue }
                report = loaded
                updateRain()
                loadedAt = Date()
                if problem == .unreachable { problem = nil }
            } catch {
                guard place == Defaults[.weatherPlace] else { continue }
                logger.error("Météo indisponible : \(error.localizedDescription)")
                problem = .unreachable
            }
            return
        }
    }

    // MARK: Lieu

    func choose(_ place: WeatherPlace) async {
        Defaults[.weatherFollowsLocation] = false
        Defaults[.weatherPlace] = place
        report = nil
        problem = nil
        loadedAt = .distantPast
        // Une demande de position restée sans réponse ne doit pas bloquer la ville choisie.
        locator.cancel()
        await refresh()
    }

    func useCurrentLocation() async {
        Defaults[.weatherFollowsLocation] = true
        report = nil
        loadedAt = .distantPast
        await refresh(waitsForLocation: true)
    }

    func forgetPlace() {
        Defaults.reset(.weatherPlace, .weatherFollowsLocation)
        report = nil
        problem = nil
        loadedAt = .distantPast
    }

    private func updateLocation() async {
        guard !isLocating else { return }
        isLocating = true
        defer { isLocating = false }
        do {
            let found = if let locate { try await locate() } else { try await locator.locate() }
            guard Defaults[.weatherFollowsLocation] else { return }
            let place = Self.rounded(name: "", found.latitude, found.longitude)
            if place != Defaults[.weatherPlace] { Defaults[.weatherPlace] = place }
            if problem == .locationDenied { problem = nil }
        } catch {
            guard Defaults[.weatherFollowsLocation] else { return }
            logger.error("Position indisponible : \(error.localizedDescription)")
            // La dernière position connue reste utilisable. Sans réponse n'est pas un refus.
            if (error as? CLError)?.code == .denied { problem = .locationDenied }
        }
    }

    static func rounded(name: String, _ latitude: Double, _ longitude: Double) -> WeatherPlace {
        WeatherPlace(
            name: name, latitude: (latitude * 100).rounded() / 100,
            longitude: (longitude * 100).rounded() / 100)
    }

    func search(_ text: String) async throws -> [WeatherPlace] {
        struct Response: Decodable {
            struct Place: Decodable {
                let name: String, admin1: String?, country: String?, latitude: Double, longitude: Double
            }
            let results: [Place]?
        }
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return [] }
        let url = Self.url(
            "https://geocoding-api.open-meteo.com/v1/search",
            [
                "name": query, "count": "4", "format": "json",
                "language": Locale.current.language.languageCode?.identifier ?? "en",
            ])
        let response = try JSONDecoder().decode(Response.self, from: await fetch(url))
        return (response.results ?? []).map { place in
            let name = [place.name, place.admin1, place.country].compactMap { $0 }
                .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            return Self.rounded(name: name.joined(separator: ", "), place.latitude, place.longitude)
        }
    }

    // MARK: Réseau

    static func forecastURL(for place: WeatherPlace) -> URL? {
        url(
            "https://api.open-meteo.com/v1/forecast",
            [
                "latitude": String(place.latitude), "longitude": String(place.longitude),
                "current": "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day",
                "hourly": "temperature_2m,weather_code,precipitation_probability,is_day",
                "daily": "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset",
                "minutely_15": "precipitation", "forecast_minutely_15": "8",
                "timezone": "auto", "timeformat": "unixtime", "forecast_days": "6",
            ])
    }

    private static func url(_ base: String, _ query: [String: String]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components?.url
    }

    private func fetch(_ url: URL?) async throws -> Data {
        guard let url else { throw URLError(.badURL) }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// Recherche d'une ville pendant la frappe (réglages et première ouverture).
@MainActor
@Observable
final class CitySearch {
    var query = ""
    private(set) var results: [WeatherPlace] = []
    private(set) var message: LocalizedStringKey?

    func run() async {
        message = nil
        guard query.count >= 2 else { return results = [] }
        // Attendre une pause dans la frappe évite une requête par lettre.
        do {
            try await Task.sleep(for: .milliseconds(400))
            let found = try await WeatherManager.shared.search(query)
            guard !Task.isCancelled else { return }
            results = found
            message = found.isEmpty ? "No city found" : nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            message = "Search unavailable"
        }
    }
}

/// Une position à la demande, au kilomètre près.
@MainActor
private final class Locator: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?
    private var limit: Task<Void, Never>?
    /// macOS peut ne jamais répondre ; la première fois, il faut laisser le temps de lire sa question.
    private static let answerTime: Duration = .seconds(10), questionTime: Duration = .seconds(60)

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locate() async throws -> CLLocationCoordinate2D {
        guard continuation == nil else { throw CLError(.locationUnknown) }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let time = manager.authorizationStatus == .notDetermined ? Self.questionTime : Self.answerTime
            limit = Task { [weak self] in
                try? await Task.sleep(for: time)
                if !Task.isCancelled { self?.finish(.failure(CLError(.locationUnknown))) }
            }
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(.failure(CLError(.denied)))
            default: manager.requestLocation()
            }
        }
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func finish(_ result: Result<CLLocationCoordinate2D, Error>) {
        limit?.cancel()
        limit = nil
        continuation?.resume(with: result)
        continuation = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: finish(.failure(CLError(.denied)))
        default: manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last { finish(.success(location.coordinate)) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(error))
    }
}
