//
//  SettingsModuleSections.swift
//  MyNotch
//
//  Rubriques Temps, Chrono, Météo et Bluetooth de la page Contenu.
//

import Defaults
import SwiftUI

// MARK: - Temps

struct TimersSection: View {
    @Default(.timeTools) private var tools
    @Default(.timerLayout) private var layout
    @Default(.timerPresets) private var presets
    @Default(.pomodoroWork) private var work
    @Default(.pomodoroBreak) private var shortBreak
    @Default(.pomodoroLongBreak) private var longBreak
    @Default(.timerSound) private var sound

    private static let presetChoices = [1, 5, 10, 15, 20, 25, 30, 45, 60, 90]
    private static let maximumPresets = 4

    private enum Rhythm { case classic, long }

    private var rhythm: Rhythm? {
        switch Pomodoro.Lengths(work: work, shortBreak: shortBreak, longBreak: longBreak) {
        case .classic: return .classic
        case .long: return .long
        default: return nil
        }
    }

    var body: some View {
        SettingsRow("Tools", selection: $tools, label: \.label)
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Quick durations", key: .showTimerPresets)
                SettingsToggleChip("End time", key: .showTimerEnd)
                if tools != .separate {
                    SettingsToggleChip("Laps", key: .showLaps)
                    SettingsToggleChip("Hundredths", key: .showHundredths)
                }
            }
        }
        SettingsRow(title: "Quick durations", detail: "4 at most, in minutes") {
            ChipFlow {
                ForEach(Self.presetChoices, id: \.self) { minutes in
                    let isOn = presets.contains(minutes)
                    SettingsChip(title: Text(verbatim: "\(minutes)"), isOn: isOn) {
                        presets = isOn ? presets.filter { $0 != minutes } : (presets + [minutes]).sorted()
                    }
                    .disabled(!isOn && presets.count >= Self.maximumPresets)
                }
            }
            .frame(maxWidth: 440, alignment: .trailing)
        }
        if tools == .withPomodoro {
            SettingsRow(title: "Pomodoro", detail: "Work and break, in minutes") {
                SlidingSegment(
                    items: [SegmentOption(Rhythm.classic, "25 / 5"), SegmentOption(.long, "50 / 10")],
                    selection: rhythm
                ) { choose($0 == .classic ? .classic : .long) }
            }
            minutes("Work", $work, 5...120)
            minutes("Break", $shortBreak, 1...30)
            minutes("Long break", $longBreak, 5...60, detail: "After 4 cycles")
        }
        SettingsMenu(title: "Sound at the end", selection: $sound) {
            ForEach(TimerSound.allCases) { Text($0.label).tag($0) }
        }
        .onChange(of: sound) { sound.play() }
    }

    private func choose(_ lengths: Pomodoro.Lengths) {
        work = lengths.work
        shortBreak = lengths.shortBreak
        longBreak = lengths.longBreak
    }

    private func minutes(
        _ title: LocalizedStringKey, _ value: Binding<Int>, _ range: ClosedRange<Int>,
        detail: LocalizedStringKey? = nil
    ) -> some View {
        SettingsRow(title: title, detail: detail) {
            Stepper(value: value, in: range, step: value.wrappedValue >= 10 && range.upperBound > 30 ? 5 : 1) {
                Text("\(value.wrappedValue) min").font(.system(size: 13).monospacedDigit())
            }
        }
    }
}

struct StopwatchSection: View {
    @Default(.stopwatchLayout) private var layout

    var body: some View {
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Laps", key: .showLaps)
                SettingsToggleChip("Hundredths", key: .showHundredths)
            }
        }
    }
}

// MARK: - Météo

struct WeatherSection: View {
    private let weather = WeatherManager.shared
    @Default(.weatherLayout) private var layout
    @Default(.weatherUnit) private var unit

    var body: some View {
        WeatherPlaceRows()
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Low / high", key: .showMinMax)
                SettingsToggleChip("Feels like", key: .showFeelsLike)
                SettingsToggleChip("Rain", key: .showRain)
                SettingsToggleChip("Wind", key: .showWind)
                SettingsToggleChip("Place", key: .showWeatherPlace)
            }
        }
        SettingsRow("Unit", selection: $unit, label: \.label)
        SettingsRow(title: "Weather data by Open-Meteo.com", detail: "Only an approximate position is sent, within about 1 km") {
            NotchCapsuleButton(title: "See") {
                if let url = URL(string: "https://open-meteo.com/") { NSWorkspace.shared.open(url) }
            }
        }
    }
}

private struct WeatherPlaceRows: View {
    private let weather = WeatherManager.shared
    @Default(.weatherPlace) private var place
    @Default(.weatherFollowsLocation) private var followsLocation
    @State private var query = ""
    @State private var results: [WeatherPlace] = []
    @State private var message: LocalizedStringKey?

    private var current: Text {
        if followsLocation { return Text("Current location") }
        return place.map { Text(verbatim: $0.name) } ?? Text("No place chosen")
    }

    var body: some View {
        SettingsRow(title: "Place") {
            HStack(spacing: 8) {
                current.font(.system(size: 13)).foregroundStyle(NotchTheme.secondary).lineLimit(1)
                if place != nil || followsLocation {
                    NotchCapsuleButton(title: "Forget") { weather.forgetPlace() }
                }
                if !followsLocation {
                    NotchCapsuleButton(title: "Use my location") { Task { await weather.useCurrentLocation() } }
                }
            }
        }
        if weather.problem == .locationDenied {
            SettingsRow(title: "Location not allowed", detail: "Allow it in System Settings, or choose a city") {
                NotchCapsuleButton(title: "Open System Settings") {
                    if let url = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                    {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
        SettingsRow(title: "Choose a city", detail: message) {
            TextField("City name", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(NotchTheme.tile))
                .frame(width: 240)
        }
        .task(id: query) { await search() }
        if !results.isEmpty {
            ChipFlow {
                ForEach(results, id: \.self.identity) { result in
                    SettingsChip(title: Text(verbatim: result.name), icon: "mappin", isOn: false) {
                        query = ""
                        Task { await weather.choose(result) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.vertical, 10)
        }
    }

    private func search() async {
        message = nil
        guard query.count >= 2 else { return results = [] }
        // Attendre une pause dans la frappe évite une requête par lettre.
        do {
            try await Task.sleep(for: .milliseconds(400))
            let found = try await weather.search(query)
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

private extension WeatherPlace {
    var identity: String { "\(name) \(latitude) \(longitude)" }
}

// MARK: - Bluetooth

struct BluetoothSection: View {
    private let bluetooth = BluetoothManager.shared
    @Default(.bluetoothLayout) private var layout
    @Default(.hiddenDevices) private var hidden

    var body: some View {
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Percentage", key: .showDeviceLevel)
                SettingsToggleChip("Name", key: .showDeviceName)
            }
        }
        SettingsRow(title: "Devices", detail: "Those connected now") {
            if bluetooth.devices.isEmpty {
                Text("No device connected").font(.system(size: 13)).foregroundStyle(NotchTheme.secondary)
            } else {
                ChipFlow {
                    ForEach(bluetooth.devices) { device in
                        let isHidden = hidden.contains(device.id)
                        SettingsChip(title: Text(verbatim: device.name), icon: device.icon, isOn: !isHidden) {
                            hidden = isHidden ? hidden.filter { $0 != device.id } : hidden + [device.id]
                        }
                    }
                }
                .frame(maxWidth: 440, alignment: .trailing)
            }
        }
        .task { await bluetooth.refresh() }
    }
}
