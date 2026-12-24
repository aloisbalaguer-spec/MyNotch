//
//  ModulesSelfCheck.swift
//  MyNotch
//
//  Contrôle du temps, de la météo, du Bluetooth et de la concentration (Debug seulement).
//

#if DEBUG
import Defaults
import Foundation

extension NotchSelfCheck {
    static func checkTime() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

        var timer = Countdown(300)
        timer.start(at: start)
        expect(timer.remaining(at: at(100)) == 200, "minuteur : temps restant")
        timer.pause(at: at(100))
        expect(timer.remaining(at: at(900)) == 200 && !timer.isRunning, "minuteur en pause : rien ne bouge")
        timer.start(at: at(900))
        expect(!timer.isOver(at: at(1099)) && timer.isOver(at: at(1100)), "minuteur : fin à l'heure")
        expect(timer.remaining(at: at(99_999)) == 0, "après une longue veille : 0, jamais négatif")
        timer.adjust(by: 60, at: at(1000))
        expect(timer.remaining(at: at(1000)) == 160, "une minute de plus en marche")
        timer.adjust(by: -600, at: at(1000))
        expect(timer.remaining(at: at(1000)) == 60, "jamais moins d'une minute")

        var watch = Stopwatch()
        watch.start(at: start)
        watch.lap(at: at(10))
        watch.pause(at: at(30))
        watch.start(at: at(100))
        expect(watch.elapsed(at: at(105)) == 35 && watch.laps == [10], "chrono : pause et tour")

        var pomodoro = Pomodoro(.classic)
        pomodoro.countdown.start(at: start)
        var phases: [Pomodoro.Phase] = []
        for _ in 0..<8 {
            pomodoro.advance(.classic, at: start)
            phases.append(pomodoro.phase)
        }
        expect(
            phases == [
                .shortBreak, .work, .shortBreak, .work, .shortBreak, .work, .longBreak, .work,
            ] && pomodoro.cycle == 1, "Pomodoro : longue pause après 4 cycles")
        expect(pomodoro.countdown.isRunning && pomodoro.countdown.total == 1500, "Pomodoro : enchaîne seul")

        expect(ClockText.remaining(1499.2) == "25:00" && ClockText.remaining(0) == "00:00", "écriture du minuteur")
        expect(ClockText.elapsed(3_899) == "1:04:59", "écriture au-delà d'une heure")
    }

    static func checkReports() {
        let bluetooth = """
            {"SPBluetoothDataType":[{"device_connected":[
            {"Souris":{"device_address":"B","device_minorType":"Mouse","device_batteryLevelMain":"18 %"}},
            {"AirPods Pro":{"device_address":"A","device_minorType":"Headphones",
            "device_batteryLevelLeft":"80\\u00a0%","device_batteryLevelRight":"75%","device_batteryLevelCase":"10%"}},
            {"Enceinte":{"device_address":"C"}}],
            "device_not_connected":[{"Clavier":{"device_address":"D"}}]}]}
            """
        let devices = (try? BluetoothDevice.connected(in: Data(bluetooth.utf8))) ?? []
        expect(devices.map(\.name) == ["AirPods Pro", "Enceinte", "Souris"], "appareils connectés seulement")
        expect(devices.map(\.level) == [75, nil, 18], "batterie : écouteur le moins chargé, inconnue acceptée")
        expect((try? BluetoothDevice.connected(in: Data("{}".utf8))) == nil, "rapport Bluetooth abîmé refusé")

        let weather = """
            {"current":{"time":1000,"temperature_2m":9.6,"apparent_temperature":7,"weather_code":61,
            "wind_speed_10m":14,"is_day":1},"hourly":{"time":[0,3600,7200,10800],
            "temperature_2m":[8,9,null,11],"weather_code":[0,1,2,3],"precipitation_probability":[5,null,7,8],
            "is_day":[1,1,1,0]},"daily":{"time":[0],"weather_code":[3],
            "temperature_2m_max":[11],"temperature_2m_min":[4]}}
            """
        let report = try? WeatherReport(json: Data(weather.utf8))
        expect(report?.hours.count == 3, "météo : une heure sans donnée est ignorée")
        expect(report?.rain(at: Date(timeIntervalSince1970: 1000)) == 5, "météo : pluie de l'heure en cours")
        expect(report?.sky.symbol == "cloud.rain.fill", "météo : pluie reconnue")
        expect((try? WeatherReport(json: Data("{}".utf8))) == nil, "réponse météo abîmée refusée")
        expect(WeatherUnit.fahrenheit.format(9) == "48°" && WeatherUnit.celsius.format(9.6) == "10°", "unités")
        let place = WeatherManager.rounded(name: "", 48.85661, 2.35222)
        expect(place.latitude == 48.86 && place.longitude == 2.35, "position arrondie avant l'envoi")
    }

    /// Vrais services, puis remise des réglages comme avant.
    static func checkServices() async {
        let store = UserDefaults.standard
        let before = store.persistentDomain(forName: bundleIdentifier) ?? [:]
        defer { store.setPersistentDomain(before, forName: bundleIdentifier) }

        let raw = await XPCHelperClient.shared.bluetoothReport()
        expect(raw.flatMap { try? BluetoothDevice.connected(in: $0) } != nil, "vrai rapport Bluetooth lu")

        let weather = WeatherManager.shared
        let cities = (try? await weather.search("Paris")) ?? []
        expect(cities.first?.name.hasPrefix("Paris") == true, "recherche d'une ville")
        if let city = cities.first { await weather.choose(city) }
        expect(weather.report?.nextHours(4).count == 4 && weather.report?.days.count == 6, "vraie météo reçue")
        // Deux villes choisies coup sur coup : la dernière gagne.
        let other = WeatherManager.rounded(name: "Lyon", 45.75, 4.85)
        let first = Task { await weather.choose(cities.first ?? other) }
        while !weather.isLoading { await Task.yield() }
        await weather.choose(other)
        await first.value
        for _ in 0..<50 where weather.isLoading { await pause(0.1) }
        expect(
            Defaults[.weatherPlace] == other && weather.report != nil,
            "deux choix rapides : dernière ville (\(Defaults[.weatherPlace]?.name ?? "aucune"), "
                + "météo \(weather.report == nil ? "absente" : "reçue"))")

        // Le bouton « Choisir » du panneau météo ouvre la bonne rubrique.
        SettingsWindowController.shared.showWindow(on: .weather)
        await pause(1.6)
        expect(BoringViewCoordinator.shared.currentView == .weather, "réglages ouverts sur la météo")
        SettingsWindowController.shared.close()

        weather.forgetPlace()
        expect(weather.report == nil && !weather.hasPlace, "lieu oublié")

        // Concentration : deux modes de suite, puis retour au profil de départ.
        Defaults.reset(.notchProfiles, .activeProfileID, .profileBeforeFocus)
        for (profile, expected) in [("class", "class"), ("evening", "evening"), (nil, "everyday"), (nil, "everyday")]
            as [(String?, String)]
        {
            let filter = ProfileFocusFilter()
            filter.profile = profile.map { ProfileEntity(id: $0, name: $0) }
            _ = try? await filter.perform()
            expect(Defaults[.activeProfileID] == expected, "concentration \(profile ?? "terminée") -> \(expected)")
        }

        // Un appareil qui arrive après le lancement est annoncé, pas ceux déjà là.
        let bluetooth = BluetoothManager.shared
        bluetooth.update([BluetoothDevice.samples[1]])
        bluetooth.update(BluetoothDevice.samples)
        expect(BoringViewCoordinator.shared.notice?.title == "AirPods Pro", "connexion annoncée")

        // Vraie alarme : fin avancée à maintenant.
        Defaults[.timerSound] = .none
        NotchClock.shared.startTimer(minutes: 1)
        NotchClock.shared.check(at: Date().addingTimeInterval(61))
        expect(!NotchClock.shared.countdown.isRunning, "minuteur terminé et remis à zéro")
        expect(BoringViewCoordinator.shared.notice?.icon == "bell.fill", "fin du minuteur annoncée")
    }
}
#endif
