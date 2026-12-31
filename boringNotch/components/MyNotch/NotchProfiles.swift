//
//  NotchProfiles.swift
//  MyNotch
//
//  Un profil = une photo des réglages de l'encoche. Les réglages courants sont toujours ceux du
//  profil actif : changer de profil range d'abord les réglages courants, puis applique l'autre.
//

import Defaults
import SwiftUI
import os

struct NotchProfile: Codable, Identifiable, Equatable, Defaults.Serializable {
    let id: String
    var name: String
    var icon: String
    /// Liste de propriétés : nom du réglage -> valeur. Un réglage absent a sa valeur d'origine.
    var settings: Data

    static let icons = [
        "house.fill", "book.fill", "moon.fill", "briefcase.fill", "gamecontroller.fill",
        "dumbbell.fill", "headphones", "sun.max.fill",
    ]
}

extension Defaults.Keys {
    static let notchProfiles = Key<[NotchProfile]>("notchProfiles", default: NotchProfiles.initial)
    static let activeProfileID = Key<String>("activeProfileID", default: "everyday")
}

enum NotchProfiles {
    private static let logger = Logger(subsystem: bundleIdentifier, category: "profils")

    /// Les réglages propres à chaque profil. Écran, raccourcis et système restent communs.
    private static let keys: [String] = [
        Defaults.Keys.moduleOrder.name, Defaults.Keys.showMusic.name, Defaults.Keys.showCalendar.name,
        Defaults.Keys.boringShelf.name, Defaults.Keys.notchAccent.name, Defaults.Keys.moduleAccents.name,
        Defaults.Keys.tabBarStyle.name, Defaults.Keys.glassClarity.name, Defaults.Keys.glassTint.name,
        Defaults.Keys.openNotchGlass.name, Defaults.Keys.openNotchClarity.name,
        Defaults.Keys.tabIconColor.name, Defaults.Keys.panelSize.name, Defaults.Keys.showAlbumName.name, Defaults.Keys.showTrackTime.name, Defaults.Keys.enableLyrics.name,
        Defaults.Keys.musicControlSlots.name, Defaults.Keys.showEventHours.name, Defaults.Keys.showEventPlace.name,
        Defaults.Keys.showReminders.name, Defaults.Keys.calendarSelectionState.name,
        Defaults.Keys.closedLeftSlot.name,
        Defaults.Keys.closedRightSlot.name, Defaults.Keys.showPowerStatusNotifications.name,
        Defaults.Keys.showTimer.name, Defaults.Keys.showStopwatch.name, Defaults.Keys.showWeather.name,
        Defaults.Keys.showBluetooth.name, Defaults.Keys.timeTools.name, Defaults.Keys.timerPresets.name,
        Defaults.Keys.showTimerPresets.name, Defaults.Keys.showTimerEnd.name,
        Defaults.Keys.showLaps.name, Defaults.Keys.showHundredths.name,
        Defaults.Keys.pomodoroWork.name, Defaults.Keys.pomodoroBreak.name,
        Defaults.Keys.pomodoroLongBreak.name, Defaults.Keys.timerSound.name,
        Defaults.Keys.showMinMax.name,
        Defaults.Keys.showFeelsLike.name, Defaults.Keys.showRain.name, Defaults.Keys.showWind.name,
        Defaults.Keys.showWeatherPlace.name, Defaults.Keys.showDeviceLevel.name, Defaults.Keys.showDeviceName.name,
        Defaults.Keys.showTimerNotice.name, Defaults.Keys.showBluetoothNotice.name,
        Defaults.Keys.showEventNotice.name, Defaults.Keys.eventNoticeLead.name,
        Defaults.Keys.showRainNotice.name, Defaults.Keys.showLowBatteryNotice.name,
        Defaults.Keys.closedNotchAdapts.name, Defaults.Keys.livingSky.name, Defaults.Keys.showApps.name,
        Defaults.Keys.shortcutApps.name, Defaults.Keys.showNotes.name, Defaults.Keys.showNoteText.name,
        Defaults.Keys.showNoteTasks.name, Defaults.Keys.showClipboard.name, Defaults.Keys.showCopyNotice.name,
        Defaults.Keys.showMac.name, Defaults.Keys.macMetric.name,
    ]

    static let initial: [NotchProfile] = [
        NotchProfile(id: "everyday", name: String(localized: "Everyday"), icon: "house.fill", settings: Data()),
        NotchProfile(
            id: "class", name: String(localized: "Class"), icon: "book.fill",
            settings: encode([
                Defaults.Keys.showMusic.name: false,
                Defaults.Keys.showWeather.name: false,
                Defaults.Keys.showBluetooth.name: false,
                Defaults.Keys.showBluetoothNotice.name: false,
                Defaults.Keys.notchAccent.name: NotchAccent.sage.rawValue,
                Defaults.Keys.closedLeftSlot.name: ClosedSlot.timer.rawValue,
                Defaults.Keys.closedRightSlot.name: ClosedSlot.battery.rawValue,
                Defaults.Keys.showPowerStatusNotifications.name: false,
            ]) ?? Data()),
        NotchProfile(
            id: "evening", name: String(localized: "Evening"), icon: "moon.fill",
            settings: encode([
                Defaults.Keys.showCalendar.name: false,
                Defaults.Keys.showTimer.name: false,
                Defaults.Keys.boringShelf.name: false,
                Defaults.Keys.notchAccent.name: NotchAccent.lavender.rawValue,
            ]) ?? Data()),
    ]

    // MARK: Actions

    @MainActor
    static func activate(_ id: String) {
        let profiles = Defaults[.notchProfiles]
        guard id != Defaults[.activeProfileID], let target = profiles.first(where: { $0.id == id }),
            let settings = decode(target.settings)
        else { return }
        saveCurrent()
        Defaults[.activeProfileID] = id
        for key in keys {
            if let value = settings[key] {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        // L'onglet affiché n'existe peut-être plus dans ce profil.
        let coordinator = BoringViewCoordinator.shared
        if let first = NotchViews.enabled.first, !NotchViews.enabled.contains(coordinator.currentView) {
            coordinator.currentView = first
        }
        CalendarManager.shared.updateSelectedCalendars()
        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
    }

    @MainActor
    static func activateNext() {
        let profiles = Defaults[.notchProfiles]
        guard let index = profiles.firstIndex(where: { $0.id == Defaults[.activeProfileID] }) else {
            if let first = profiles.first { activate(first.id) }
            return
        }
        activate(profiles[(index + 1) % profiles.count].id)
    }

    /// Copie le profil actif et passe sur la copie.
    @MainActor
    static func duplicateActive() {
        saveCurrent()
        let profiles = Defaults[.notchProfiles]
        guard let active = profiles.first(where: { $0.id == Defaults[.activeProfileID] }) else { return }
        let copy = NotchProfile(
            id: UUID().uuidString, name: uniqueName(active.name, among: profiles.map(\.name)),
            icon: active.icon, settings: active.settings)
        Defaults[.notchProfiles] = profiles + [copy]
        activate(copy.id)
    }

    /// Le profil actif ne peut pas être supprimé : il en reste donc toujours un.
    static func delete(_ id: String) {
        guard id != Defaults[.activeProfileID] else { return }
        Defaults[.notchProfiles] = Defaults[.notchProfiles].filter { $0.id != id }
    }

    static func update(_ id: String, name: String? = nil, icon: String? = nil) {
        Defaults[.notchProfiles] = Defaults[.notchProfiles].map { profile in
            guard profile.id == id else { return profile }
            return NotchProfile(
                id: id, name: name ?? profile.name, icon: icon ?? profile.icon, settings: profile.settings)
        }
    }

    /// La couleur d'accent d'un profil, même inactif.
    static func accent(of profile: NotchProfile) -> Color {
        if profile.id == Defaults[.activeProfileID] { return Defaults[.notchAccent].color }
        let stored = decode(profile.settings)?[Defaults.Keys.notchAccent.name] as? String
        return (stored.flatMap(NotchAccent.init) ?? .glacier).color
    }

    static func uniqueName(_ name: String, among names: [String]) -> String {
        var number = 2
        while names.contains("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }

    // MARK: Enregistrement

    private static func saveCurrent() {
        // Lecture dans le domaine de l'app seulement : une valeur d'origine reste absente.
        let stored = UserDefaults.standard.persistentDomain(forName: bundleIdentifier) ?? [:]
        // En cas d'échec, l'ancien enregistrement est gardé tel quel.
        guard let settings = encode(stored.filter { keys.contains($0.key) }) else { return }
        Defaults[.notchProfiles] = Defaults[.notchProfiles].map { profile in
            guard profile.id == Defaults[.activeProfileID] else { return profile }
            return NotchProfile(id: profile.id, name: profile.name, icon: profile.icon, settings: settings)
        }
    }

    private static func encode(_ settings: [String: Any]) -> Data? {
        do {
            return try PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
        } catch {
            logger.error("Profil non enregistré : \(error.localizedDescription)")
            return nil
        }
    }

    /// nil si les données sont illisibles : on garde alors les réglages courants.
    private static func decode(_ data: Data) -> [String: Any]? {
        guard !data.isEmpty else { return [:] }
        do {
            return try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        } catch {
            logger.error("Profil illisible : \(error.localizedDescription)")
            return nil
        }
    }
}
