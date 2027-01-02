//
//  SettingsContentPage.swift
//  MyNotch
//
//  La page d'un onglet : l'afficher, l'essentiel, puis le reste.
//

import Defaults
import EventKit
import SwiftUI

struct ModulePage: View {
    let module: NotchViews
    @Default(.timeTools) private var timeTools
    @Default(.mediaController) private var mediaController

    var body: some View {
        SettingsCard {
            SettingsRow(title: "Show this tab") { ModuleToggle(module: module) }
            main
        }
        if extraCount > 0 {
            MoreOptions(count: extraCount) {
                extra
                ModuleColorRow(module: module)
                if module == .timer, timeTools == .separate { StopwatchExtras() }
            }
        }
    }

    /// Couleur comprise. Les onglets sans autre réglage rare la montrent directement.
    private var extraCount: Int {
        switch module {
        case .music: return mediaController == .youtubeMusic ? 3 : 2
        case .calendar: return 5
        case .timer, .stopwatch: return timeTools == .separate ? 6 : 3
        case .weather: return 3
        case .shelf: return 4
        case .bluetooth, .apps, .notes, .clipboard, .mac, .finance: return 0
        }
    }

    @ViewBuilder
    private var main: some View {
        switch module {
        case .music: MusicSection()
        case .calendar: CalendarSection()
        case .timer, .stopwatch: TimersSection()
        case .weather: WeatherSection()
        case .bluetooth:
            BluetoothSection()
            ModuleColorRow(module: module)
        case .shelf: ShelfSection()
        case .apps:
            ModuleColorRow(module: module)
            AppsSection()
        case .notes:
            NotesSection()
            ModuleColorRow(module: module)
        case .clipboard: ClipboardSection()
        case .mac:
            MacSection()
            ModuleColorRow(module: module)
        case .finance:
            FinanceSection()
            ModuleColorRow(module: module)
        }
    }

    @ViewBuilder
    private var extra: some View {
        switch module {
        case .music: MusicExtras()
        case .calendar: CalendarExtras()
        case .timer, .stopwatch: TimersExtras()
        case .weather: WeatherExtras()
        case .shelf: ShelfExtras()
        case .bluetooth, .apps, .notes, .clipboard, .mac, .finance: EmptyView()
        }
    }
}

/// Le chrono séparé a son onglet, mais se règle avec le minuteur.
private struct StopwatchExtras: View {
    var body: some View {
        SettingsTitle("Stopwatch")
        SettingsRow(title: "Show this tab") { ModuleToggle(module: .stopwatch) }
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Laps", key: .showLaps)
                SettingsToggleChip("Hundredths", key: .showHundredths)
            }
        }
        ModuleColorRow(module: .stopwatch)
    }
}

private struct ModuleColorRow: View {
    let module: NotchViews
    @Default(.moduleAccents) private var moduleAccents

    var body: some View {
        SettingsRow(title: "Color") {
            AccentDots(selection: moduleAccents[module.rawValue], allowsInherit: true) { accent in
                var updated = moduleAccents
                updated[module.rawValue] = accent
                moduleAccents = updated
            }
        }
    }
}

private struct MusicSection: View {
    @Default(.musicControlSlots) private var slots

    /// Ordre d'affichage : avant puis après le bouton lecture.
    private static let order: [MusicControlButton] = [
        .favorite, .shuffle, .goBackward, .previous, .playPause, .next, .goForward, .repeatMode, .volume,
    ]

    var body: some View {
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Album", key: .showAlbumName)
                SettingsToggleChip("Lyrics", key: .enableLyrics)
                SettingsToggleChip("Elapsed time", key: .showTrackTime)
            }
        }
        SettingsRow(title: "Buttons", detail: "5 at most, with play", wraps: true) {
            ChipFlow {
                ForEach(Self.order.filter { $0 != .playPause }) { button in
                    SettingsChip(
                        title: Text(LocalizedStringKey(button.label)), icon: button.iconName,
                        isOn: slots.contains(button)
                    ) { toggle(button) }
                    .disabled(!slots.contains(button) && Self.count(slots) >= MusicControlButton.maxSlotCount)
                }
            }
            .chipColumn(460)
        }
    }

    private static func count(_ slots: [MusicControlButton]) -> Int {
        Set(slots).subtracting([.none]).union([.playPause]).count
    }

    private func toggle(_ button: MusicControlButton) {
        var chosen = Set(slots).subtracting([.none]).union([.playPause])
        if chosen.contains(button) { chosen.remove(button) } else { chosen.insert(button) }
        slots = Self.order.filter(chosen.contains)
    }
}

private struct MusicExtras: View {
    @Default(.mediaController) private var mediaController

    private var sources: [MediaControllerType] {
        MediaControllerType.allCases.filter {
            $0 != .nowPlaying || !MusicManager.shared.isNowPlayingDeprecated
        }
    }

    var body: some View {
        SettingsMenu(title: "Music source", selection: $mediaController) {
            ForEach(sources) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }
        .onChange(of: mediaController) {
            NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
        }
        if mediaController == .youtubeMusic {
            SettingsRow(title: "App for YouTube Music", detail: "This source needs a separate app") {
                NotchCapsuleButton(title: "Open on GitHub") {
                    if let url = URL(string: "https://github.com/pear-devs/pear-desktop") { NSWorkspace.shared.open(url) }
                }
            }
        }
    }
}

private struct CalendarSection: View {
    @ObservedObject private var calendarManager = CalendarManager.shared

    var body: some View {
        SettingsRow(title: "Details shown", wraps: true) {
            ChipFlow {
                SettingsToggleChip("Time", key: .showEventHours)
                SettingsToggleChip("Place", key: .showEventPlace)
                SettingsToggleChip("Reminders", key: .showReminders)
                SettingsToggleChip("Full titles", key: .showFullEventTitles)
            }
        }
        CalendarSources(
            title: "Calendars", calendars: calendarManager.eventCalendars, type: .event, privacy: "Privacy_Calendars",
            request: calendarManager.checkCalendarAuthorization)
    }
}

private struct CalendarExtras: View {
    @ObservedObject private var calendarManager = CalendarManager.shared

    var body: some View {
        CalendarSources(
            title: "Reminder lists", calendars: calendarManager.reminderLists, type: .reminder, privacy: "Privacy_Reminders",
            request: calendarManager.checkReminderAuthorization)
        SettingsToggle("Hide all-day events", key: .hideAllDayEvents)
        SettingsToggle("Hide completed reminders", key: .hideCompletedReminders)
        SettingsToggle("Start at the next event", key: .autoScrollToNextEvent)
    }
}

private struct CalendarSources: View {
    let title: LocalizedStringKey
    let calendars: [CalendarModel]
    let type: EKEntityType
    let privacy: String
    let request: () async -> Void

    @ObservedObject private var calendarManager = CalendarManager.shared

    var body: some View {
        let status = EKEventStore.authorizationStatus(for: type)
        return SettingsRow(title: title, detail: status == .fullAccess ? nil : "Access not allowed", wraps: true) {
            if status == .fullAccess {
                ChipFlow {
                    ForEach(calendars, id: \.id) { calendar in
                        let isOn = calendarManager.getCalendarSelected(calendar)
                        SettingsChip(title: Text(verbatim: calendar.title), isOn: isOn) {
                            Task { await calendarManager.setCalendarSelected(calendar, isSelected: !isOn) }
                        }
                    }
                }
                .chipColumn(440)
            } else {
                NotchCapsuleButton(title: "Allow access") {
                    if status == .notDetermined {
                        Task { await request() }
                    } else if let url = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?\(privacy)")
                    {
                        // Déjà refusé : seul l'utilisateur peut l'accorder dans les réglages de macOS.
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }
}

private struct ShelfSection: View {
    @ObservedObject private var quickShare = QuickShareService.shared
    @Default(.quickShareProvider) private var provider
    @Default(.expandedDragDetection) private var expandedDragDetection

    var body: some View {
        SettingsMenu(title: "Share with", selection: $provider) {
            ForEach(quickShare.availableProviders, id: \.id) { Text(LocalizedStringKey($0.id)).tag($0.id) }
        }
        .task { await quickShare.discoverAvailableProviders() }
        SettingsSwitch(
            title: "Open when a file comes near", detail: "While you drag it towards the notch",
            isOn: $expandedDragDetection
        )
        .onChange(of: expandedDragDetection) {
            NotificationCenter.default.post(name: .expandedDragDetectionChanged, object: nil)
        }
    }
}

private struct ShelfExtras: View {
    var body: some View {
        SettingsToggle("Open on the shelf when it has files", key: .openShelfByDefault)
        SettingsToggle("Copy files instead of moving them", key: .copyOnDrag)
        SettingsToggle("Remove from the shelf after dragging out", key: .autoRemoveShelfItems)
    }
}
