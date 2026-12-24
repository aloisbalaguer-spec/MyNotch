//
//  SettingsContentPage.swift
//  MyNotch
//
//  Page Contenu : une rubrique par module.
//

import Defaults
import EventKit
import SwiftUI

struct ContentPage: View {
    let scroll: PageScroll

    @Default(.moduleOrder) private var order
    @Default(.showMusic) private var showMusic
    @Default(.showCalendar) private var showCalendar
    @Default(.boringShelf) private var showShelf

    private var modules: [NotchViews] {
        NotchViews.enabled(order: order, music: showMusic, calendar: showCalendar, shelf: showShelf)
    }

    var body: some View {
        if modules.isEmpty {
            Text("Enable a tab first.").foregroundStyle(NotchTheme.secondary).padding(.top, 24)
        }
        ForEach(modules) { module in
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    ModuleBadge(module: module)
                    Text(module.label).font(.system(size: 20, weight: .bold))
                    Spacer()
                }
                .padding(.top, 20)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
                section(module)
                ModuleColorRow(module: module)
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(SettingsView.pageSpace)).minY } action: {
                scroll.sectionTops[module] = $0
            }
        }
        .onChange(of: modules) { _, shown in
            scroll.sectionTops = scroll.sectionTops.filter { shown.contains($0.key) }
        }
    }

    @ViewBuilder
    private func section(_ module: NotchViews) -> some View {
        switch module {
        case .music: MusicSection()
        case .calendar: CalendarSection()
        case .shelf: ShelfSection()
        }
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
    @Default(.musicLayout) private var layout
    @Default(.musicControlSlots) private var slots
    @Default(.mediaController) private var mediaController

    /// Ordre d'affichage : avant puis après le bouton lecture.
    private static let order: [MusicControlButton] = [
        .favorite, .shuffle, .goBackward, .previous, .playPause, .next, .goForward, .repeatMode, .volume,
    ]

    private var sources: [MediaControllerType] {
        MediaControllerType.allCases.filter {
            $0 != .nowPlaying || !MusicManager.shared.isNowPlayingDeprecated
        }
    }

    var body: some View {
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Album", key: .showAlbumName)
                SettingsToggleChip("Lyrics", key: .enableLyrics)
                SettingsToggleChip("Elapsed time", key: .showTrackTime)
            }
        }
        SettingsRow(title: "Buttons", detail: "5 at most, with play") {
            ChipFlow {
                ForEach(Self.order.filter { $0 != .playPause }) { button in
                    SettingsChip(
                        title: Text(LocalizedStringKey(button.label)), icon: button.iconName,
                        isOn: slots.contains(button)
                    ) { toggle(button) }
                    .disabled(!slots.contains(button) && Self.count(slots) >= MusicControlButton.maxSlotCount)
                }
            }
            .frame(maxWidth: 460, alignment: .trailing)
        }
        SettingsToggle("Glow behind the artwork", key: .lightingEffect)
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

    private static func count(_ slots: [MusicControlButton]) -> Int {
        Set(slots).subtracting([.none]).union([.playPause]).count
    }

    private func toggle(_ button: MusicControlButton) {
        var chosen = Set(slots).subtracting([.none]).union([.playPause])
        if chosen.contains(button) { chosen.remove(button) } else { chosen.insert(button) }
        slots = Self.order.filter(chosen.contains)
    }
}

private struct CalendarSection: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Default(.calendarLayout) private var layout

    var body: some View {
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Time", key: .showEventHours)
                SettingsToggleChip("Place", key: .showEventPlace)
                SettingsToggleChip("Reminders", key: .showReminders)
                SettingsToggleChip("Full titles", key: .showFullEventTitles)
            }
        }
        sources(
            "Calendars", calendarManager.eventCalendars, type: .event, privacy: "Privacy_Calendars",
            request: calendarManager.checkCalendarAuthorization)
        sources(
            "Reminder lists", calendarManager.reminderLists, type: .reminder, privacy: "Privacy_Reminders",
            request: calendarManager.checkReminderAuthorization)
        SettingsToggle("Hide all-day events", key: .hideAllDayEvents)
        SettingsToggle("Hide completed reminders", key: .hideCompletedReminders)
        SettingsToggle("Start at the next event", key: .autoScrollToNextEvent)
    }

    private func sources(
        _ title: LocalizedStringKey, _ calendars: [CalendarModel], type: EKEntityType, privacy: String,
        request: @escaping () async -> Void
    ) -> some View {
        let status = EKEventStore.authorizationStatus(for: type)
        return SettingsRow(title: title, detail: status == .fullAccess ? nil : "Access not allowed") {
            if status == .fullAccess {
                ChipFlow {
                    ForEach(calendars, id: \.id) { calendar in
                        let isOn = calendarManager.getCalendarSelected(calendar)
                        SettingsChip(title: Text(verbatim: calendar.title), isOn: isOn) {
                            Task { await calendarManager.setCalendarSelected(calendar, isSelected: !isOn) }
                        }
                    }
                }
                .frame(maxWidth: 440, alignment: .trailing)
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
    @Default(.shelfLayout) private var layout
    @Default(.quickShareProvider) private var provider
    @Default(.expandedDragDetection) private var expandedDragDetection

    var body: some View {
        SettingsRow("Layout", selection: $layout, label: \.label)
        SettingsRow(title: "Details shown") {
            ChipFlow {
                SettingsToggleChip("Drop area", key: .showShelfDropZone)
                SettingsToggleChip("Share button", key: .showShelfShare)
            }
        }
        SettingsMenu(title: "Share with", selection: $provider) {
            ForEach(quickShare.availableProviders, id: \.id) { Text(LocalizedStringKey($0.id)).tag($0.id) }
        }
        .task { await quickShare.discoverAvailableProviders() }
        SettingsToggle("Open on the shelf when it has files", key: .openShelfByDefault)
        SettingsSwitch(
            title: "Open when a file comes near", detail: "While you drag it towards the notch",
            isOn: $expandedDragDetection
        )
        .onChange(of: expandedDragDetection) {
            NotificationCenter.default.post(name: .expandedDragDetectionChanged, object: nil)
        }
        SettingsToggle("Copy files instead of moving them", key: .copyOnDrag)
        SettingsToggle("Remove from the shelf after dragging out", key: .autoRemoveShelfItems)
    }
}
