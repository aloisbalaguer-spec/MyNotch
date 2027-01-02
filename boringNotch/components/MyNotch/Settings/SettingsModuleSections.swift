//
//  SettingsModuleSections.swift
//  MyNotch
//
//  Rubriques Temps, Chrono, Météo, Bluetooth et Applications : essentiel et réglages rares.
//

import Defaults
import SwiftUI

// MARK: - Temps

struct TimersSection: View {
    @Default(.timeTools) private var tools
    @Default(.pomodoroWork) private var work
    @Default(.pomodoroBreak) private var shortBreak
    @Default(.pomodoroLongBreak) private var longBreak
    @Default(.timerSound) private var sound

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
                Text("\(value.wrappedValue) min").scaledFont(TextSize.body, isMonospaced: true)
            }
            .scaledControl()
        }
    }
}

struct TimersExtras: View {
    @Default(.timeTools) private var tools
    @Default(.timerPresets) private var presets

    private static let presetChoices = [1, 5, 10, 15, 20, 25, 30, 45, 60, 90]
    private static let maximumPresets = 4

    var body: some View {
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Quick durations", key: .showTimerPresets)
                SettingsToggleChip("End time", key: .showTimerEnd)
                if tools != .separate {
                    SettingsToggleChip("Laps", key: .showLaps)
                    SettingsToggleChip("Hundredths", key: .showHundredths)
                }
            }
        }
        SettingsRow(title: "Quick durations", detail: "4 at most, in minutes", wraps: true) {
            ChipFlow {
                ForEach(Self.presetChoices, id: \.self) { minutes in
                    let isOn = presets.contains(minutes)
                    SettingsChip(title: Text(verbatim: "\(minutes)"), isOn: isOn) {
                        presets = isOn ? presets.filter { $0 != minutes } : (presets + [minutes]).sorted()
                    }
                    .disabled(!isOn && presets.count >= Self.maximumPresets)
                }
            }
            .chipColumn(440)
        }
    }
}

// MARK: - Météo

struct WeatherSection: View {
    var body: some View {
        WeatherPlaceRows()
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Low / high", key: .showMinMax)
                SettingsToggleChip("Feels like", key: .showFeelsLike)
                SettingsToggleChip("Rain", key: .showRain)
                SettingsToggleChip("Wind", key: .showWind)
                SettingsToggleChip("Place", key: .showWeatherPlace)
            }
        }
        SettingsToggle("Living sky", detail: "Sun, clouds, rain and snow move while the tab is open", key: .livingSky)
    }
}

struct WeatherExtras: View {
    @Default(.weatherUnit) private var unit

    var body: some View {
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
    @State private var search = CitySearch()

    private var current: Text {
        if followsLocation { return Text("Current location") }
        return place.map { Text(verbatim: $0.name) } ?? Text("No place chosen")
    }

    var body: some View {
        SettingsRow(title: "Place") {
            HStack(spacing: 8) {
                current.scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary).lineLimit(1)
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
        SettingsRow(title: "Choose a city", detail: search.message) {
            TextField("City name", text: $search.query)
                .textFieldStyle(.plain)
                .scaledFont(TextSize.body)
                .scaledPadding(.horizontal, 12).scaledPadding(.vertical, 7)
                .background(Capsule().fill(NotchTheme.tile))
                .scaledFrame(width: 240)
        }
        .task(id: search.query) { await search.run() }
        if !search.results.isEmpty {
            ChipFlow {
                ForEach(search.results, id: \.self) { result in
                    SettingsChip(title: Text(verbatim: result.name), icon: "mappin", isOn: false) {
                        search.query = ""
                        Task { await weather.choose(result) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .scaledPadding(.vertical, 10)
        }
    }
}

// MARK: - Bluetooth

struct BluetoothSection: View {
    private let bluetooth = BluetoothManager.shared
    @Default(.hiddenDevices) private var hidden

    var body: some View {
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Percentage", key: .showDeviceLevel)
                SettingsToggleChip("Name", key: .showDeviceName)
            }
        }
        SettingsRow(title: "Devices", detail: "Those connected now", wraps: true) {
            if bluetooth.devices.isEmpty {
                Text("No device connected").scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary)
            } else {
                ChipFlow {
                    ForEach(bluetooth.devices) { device in
                        let isHidden = hidden.contains(device.id)
                        SettingsChip(title: Text(verbatim: device.name), icon: device.icon, isOn: !isHidden) {
                            hidden = isHidden ? hidden.filter { $0 != device.id } : hidden + [device.id]
                        }
                    }
                }
                .chipColumn(440)
            }
        }
        .task { await bluetooth.refresh() }
    }
}

// MARK: - Applications

struct AppsSection: View {
    @Default(.shortcutApps) private var chosen
    @State private var installed: [NotchApp]?
    @State private var query = ""

    private var results: [NotchApp] {
        let all = installed ?? []
        return query.isEmpty ? all : all.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        SettingsRow(title: "Apps shown", detail: "Click an app to add or remove it") {
            Text("\(chosen.count) of \(NotchApp.maximum)")
                .scaledFont(TextSize.body, isMonospaced: true).foregroundStyle(NotchTheme.secondary)
        }
        SettingsRow(title: "Search") {
            TextField("App name", text: $query)
                .textFieldStyle(.plain).scaledFont(TextSize.body)
                .scaledPadding(.horizontal, 12).scaledPadding(.vertical, 7)
                .background(Capsule().fill(NotchTheme.tile))
                .scaledFrame(width: 240)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
            ForEach(results) { app in cell(app) }
        }
        .scaledPadding(.vertical, 12)
        .overlay { if installed == nil { ProgressView().controlSize(.small) } }
        .task { if installed == nil { installed = await Task.detached { NotchApp.installed() }.value } }
    }

    private func cell(_ app: NotchApp) -> some View {
        let isOn = chosen.contains(app.id)
        let isPossible = isOn || chosen.count < NotchApp.maximum
        return Button {
            chosen = isOn ? chosen.filter { $0 != app.id } : chosen + [app.id]
        } label: {
            VStack(spacing: 4) {
                Image(nsImage: app.icon).resizable().scaledFrame(width: 40, height: 40)
                Text(verbatim: app.name).scaledFont(TextSize.caption).lineLimit(1)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Radius.block).fill(isOn ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.clear)))
            .overlay(alignment: .topTrailing) {
                if isOn { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).padding(5) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
        .disabled(!isPossible)
        .opacity(isPossible ? 1 : 0.4)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Notes, presse-papiers, état du Mac

struct NotesSection: View {
    var body: some View {
        SettingsRow(title: "What to show", detail: "Your notes stay on this Mac", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Free text", key: .showNoteText)
                SettingsToggleChip("Tasks", key: .showNoteTasks)
            }
        }
    }
}

struct ClipboardSection: View {
    private let store = ClipboardStore.shared
    @Default(.showClipboard) private var isOn

    var body: some View {
        SettingsRow(title: "Access to your copies", detail: "Passwords and files are ignored") {
            if store.isAllowed {
                SettingsBadge(text: isOn ? "Allowed" : "Off")
            } else {
                NotchCapsuleButton(title: "Allow access") { store.requestAccess() }
            }
        }
        SettingsRow(title: "Kept copies", detail: "20 at most, never written to disk, erased at midnight") {
            NotchCapsuleButton(title: "Erase now") { store.clear() }.disabled(store.items.isEmpty)
        }
        SettingsToggle("Announce each copy", detail: "“Copied” appears in the notch", key: .showCopyNotice)
    }
}

struct MacSection: View {
    @Default(.macMetric) private var metric

    var body: some View {
        SettingsRow("Measure shown", detail: "Measured only while it is shown", selection: $metric, label: \.label)
    }
}

struct FinanceSection: View {
    @Default(.financeView) private var view

    var body: some View {
        SettingsRow("View shown first", detail: "Amounts come from MyMoney and are never changed here", selection: $view, label: \.label)
    }
}
