//
//  Welcome.swift
//  MyNotch
//
//  Première ouverture, dans l'encoche : bonjour, musique, météo, accès, gestes, c'est prêt.
//

import AppKit
import AVFoundation
import Defaults
import EventKit
import SwiftUI

@MainActor
@Observable
final class Welcome {
    static let shared = Welcome()

    enum Step: CaseIterable {
        case hello, music, city, access, gestures, ready

        /// Taille sous la barre de menus ; `NotchSelfCheck` vérifie que chaque page y tient.
        var size: CGSize {
            switch self {
            case .hello: return CGSize(width: 420, height: 156)
            case .music: return CGSize(width: 660, height: 212)
            case .city: return CGSize(width: 660, height: 226)
            case .access: return CGSize(width: 660, height: 230)
            case .gestures: return CGSize(width: 660, height: 254)
            case .ready: return CGSize(width: 660, height: 136)
            }
        }
    }

    /// Plus haute page : la fenêtre de l'encoche doit pouvoir la contenir.
    static let maximumHeight = Step.allCases.map(\.size.height).max() ?? 0

    private(set) var step = Step.hello
    private(set) var steps = Step.allCases
    /// L'encoche qui montre l'accueil ; `nil` quand il est terminé.
    // ponytail: un écran débranché pendant l'accueil l'interrompt, il revient au prochain lancement ;
    // le transférer à un autre écran si cela gêne.
    private(set) var host: BoringViewModel?

    /// Appliquée en passant à la suite : essayer un choix ne lance aucune demande d'accès.
    var source = Defaults[.mediaController]

    var isRunning: Bool { host != nil }
    /// Étapes comptées par les points du bas.
    var countedSteps: [Step] { steps.filter { $0 != .hello } }

    func start(in host: BoringViewModel, steps: [Step] = Step.allCases) {
        guard let first = steps.first else { return }
        self.steps = steps
        self.host = host
        source = Self.sources.contains(Defaults[.mediaController])
            ? Defaults[.mediaController] : Self.sources.first ?? .appleMusic
        show(first)
    }

    func next() {
        if step == .music { applySource() }
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return finish() }
        show(steps[index + 1])
    }

    func back() {
        guard let index = steps.firstIndex(of: step), index > 0, steps[index - 1] != .hello else { return }
        show(steps[index - 1])
    }

    var canGoBack: Bool { countedSteps.first != step && step != .hello }

    func finish() {
        guard let host else { return }
        if steps.contains(.ready) { BoringViewCoordinator.shared.firstLaunch = false }
        withAnimation(Self.animation) {
            self.host = nil
            host.close()
        }
        releaseKeyboard()
    }

    static var sources: [MediaControllerType] {
        MediaControllerType.allCases.filter {
            $0 != .nowPlaying || !MusicManager.shared.isNowPlayingDeprecated
        }
    }

    private static var animation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : NotchTheme.openAnimation
    }

    private func show(_ step: Step) {
        withAnimation(Self.animation) {
            self.step = step
            host?.showWelcome(step.size)
        }
        if step != .hello { takeKeyboard() }
    }

    /// Entrée continue, et le nom de la ville s'écrit sans cliquer d'abord dans le champ.
    private func takeKeyboard() {
        let windows = NSApp.windows.filter { $0 is BoringNotchSkyLightWindow && $0.isVisible }
        (windows.first { $0.screen?.displayUUID == host?.screenUUID } ?? windows.first)?.makeKey()
    }

    /// Un changement d'écran remet l'encoche à sa taille fermée.
    func refreshSize() { host?.showWelcome(step.size) }

    private func applySource() {
        guard source != Defaults[.mediaController] else { return }
        Defaults[.mediaController] = source
        NotificationCenter.default.post(name: .mediaControllerChanged, object: nil)
    }

    /// Rend le clavier à l'app de devant : l'encoche ne le prend que pendant l'accueil.
    private func releaseKeyboard() {
        for window in NSApp.windows where window is BoringNotchSkyLightWindow && window.isKeyWindow {
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
    }
}

// MARK: - Accès

@MainActor
@Observable
final class WelcomeAccess {
    enum Item: CaseIterable, Identifiable {
        case calendar, reminders, accessibility, camera

        var id: Self { self }

        var icon: String {
            switch self {
            case .calendar: return "calendar"
            case .reminders: return "checklist"
            case .accessibility: return "speaker.wave.2.fill"
            case .camera: return "web.camera.fill"
            }
        }

        var title: LocalizedStringKey {
            switch self {
            case .calendar: return "Calendar"
            case .reminders: return "Reminders"
            case .accessibility: return "Accessibility"
            case .camera: return "Camera"
            }
        }

        var detail: LocalizedStringKey {
            switch self {
            case .calendar: return "Show your events"
            case .reminders: return "Next to your events"
            case .accessibility: return "Volume and brightness"
            case .camera: return "The mirror, nothing is recorded"
            }
        }

        var privacyPane: String {
            switch self {
            case .calendar: return "Privacy_Calendars"
            case .reminders: return "Privacy_Reminders"
            case .accessibility: return "Privacy_Accessibility"
            case .camera: return "Privacy_Camera"
            }
        }
    }

    private(set) var granted: Set<Item> = []
    /// Demandés, mais pas encore accordés dans les réglages de macOS.
    private(set) var waiting: Set<Item> = []

    func toggle(_ item: Item) async {
        if granted.contains(item) { turnOff(item) } else { await turnOn(item) }
        await refresh()
    }

    /// Relit l'état réel ; l'accessibilité peut être accordée plus tard, depuis les réglages de macOS.
    func refresh() async {
        if waiting.contains(.accessibility), await XPCHelperClient.shared.isAccessibilityAuthorized() {
            Defaults[.hudReplacement] = true
        }
        let current = Set(Item.allCases.filter(Self.isOn))
        if current != granted { granted = current }
        if !waiting.isDisjoint(with: current) { waiting.subtract(current) }
    }

    private static func isOn(_ item: Item) -> Bool {
        switch item {
        case .calendar: return EKEventStore.authorizationStatus(for: .event) == .fullAccess
        case .reminders: return EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        case .accessibility: return Defaults[.hudReplacement]
        case .camera:
            return Defaults[.showMirror] && AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        }
    }

    private func turnOn(_ item: Item) async {
        switch item {
        case .calendar:
            guard EKEventStore.authorizationStatus(for: .event) == .notDetermined else { return openSettings(item) }
            await CalendarManager.shared.checkCalendarAuthorization()
        case .reminders:
            guard EKEventStore.authorizationStatus(for: .reminder) == .notDetermined else {
                return openSettings(item)
            }
            await CalendarManager.shared.checkReminderAuthorization()
        case .accessibility:
            if await XPCHelperClient.shared.isAccessibilityAuthorized() {
                Defaults[.hudReplacement] = true
            } else {
                waiting.insert(item)
                XPCHelperClient.shared.requestAccessibilityAuthorization()
            }
        case .camera:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: Defaults[.showMirror] = true
            case .notDetermined:
                guard await AVCaptureDevice.requestAccess(for: .video) else { return }
                Defaults[.showMirror] = true
                WebcamManager.shared.checkAndRequestVideoAuthorization()
            default: openSettings(item)
            }
        }
    }

    private func turnOff(_ item: Item) {
        switch item {
        // Seul l'utilisateur peut retirer un accès déjà accordé.
        case .calendar, .reminders: openSettings(item)
        case .accessibility: Defaults[.hudReplacement] = false
        case .camera: Defaults[.showMirror] = false
        }
    }

    private func openSettings(_ item: Item) {
        let address = "x-apple.systempreferences:com.apple.preference.security?\(item.privacyPane)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
}
