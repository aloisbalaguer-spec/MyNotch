//
//  SoftwareUpdate.swift
//  MyNotch
//
//  Les mises à jour : Sparkle cherche, télécharge, vérifie et installe ; MyNotch montre où il en est.
//

import AppKit
import Defaults
import Sparkle
import SwiftUI

extension Defaults.Keys {
    /// Numéro de la dernière version lancée : un changement s'annonce une fois.
    static let lastLaunchedBuild = Key<String?>("lastLaunchedBuild")
}

/// Qui installe une nouvelle version.
enum UpdateChoice: String, CaseIterable, Identifiable {
    case click, night

    var id: String { rawValue }
    var label: LocalizedStringKey { self == .click ? "Me, with one click" : "At night" }
}

@MainActor
@Observable
final class SoftwareUpdate: NSObject {
    static let shared = SoftwareUpdate()

    enum Phase: Equatable {
        case idle, checking, upToDate, available, restarting
        /// De 0 à 1, téléchargement puis préparation.
        case installing(Double)
        case failed(isOffline: Bool)
    }

    private(set) var phase = Phase.idle
    /// Version plus récente que celle-ci. Reste connue après « Plus tard ».
    private(set) var newVersion: String?
    private(set) var choice = UpdateChoice.click
    private(set) var checksAutomatically = true

    var isAvailable: Bool { newVersion != nil }
    var isBusy: Bool {
        switch phase {
        case .checking, .installing, .restarting: return true
        case .idle, .upToDate, .available, .failed: return false
        }
    }
    /// Faux sans flux ni clé propres à MyNotch : le flux de Boring Notch remplacerait l'app par l'originale.
    var canCheck: Bool { updater != nil && !isBusy }

    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    private static var currentBuild: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "" }

    private static let downloadShare = 0.85
    private static let reminderDelay: TimeInterval = 24 * 3600

    @ObservationIgnored private var updater: SPUUpdater?
    /// La prochaine version trouvée s'installe sans redemander.
    @ObservationIgnored private var wantsInstall = false
    /// Installe tout de suite la version déjà préparée en silence.
    @ObservationIgnored private var installPrepared: (() -> Void)?
    @ObservationIgnored private var expectedLength: UInt64 = 0
    @ObservationIgnored private var receivedLength: UInt64 = 0
    @ObservationIgnored private var lastReminder = Date.distantPast
    @ObservationIgnored private var loop: Task<Void, Never>?

    // MARK: Démarrer

    func start() {
        announceIfUpdated()
        let info = Bundle.main.infoDictionary
        guard info?["SUFeedURL"] is String, info?["SUPublicEDKey"] is String else { return }
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        do { try updater.start() } catch {
            phase = .failed(isOffline: false)
            return NSLog("Mises à jour indisponibles : %@", error.localizedDescription)
        }
        self.updater = updater
        choice = updater.automaticallyDownloadsUpdates ? .night : .click
        checksAutomatically = updater.automaticallyChecksForUpdates
        loop = Task { [weak self] in
            // Une version remise à plus tard est oubliée quand l'app redémarre : on la recherche.
            try? await Task.sleep(for: .seconds(5))
            self?.checkQuietly()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                self?.tendPrepared()
            }
        }
    }

    // MARK: Réglages

    func choose(_ choice: UpdateChoice) {
        self.choice = choice
        updater?.automaticallyDownloadsUpdates = choice == .night
        if choice == .night { checkQuietly() }
    }

    func setChecksAutomatically(_ isOn: Bool) {
        checksAutomatically = isOn
        updater?.automaticallyChecksForUpdates = isOn
    }

    // MARK: Chercher et installer

    func check() {
        guard canCheck else { return }
        // Déjà préparée : rien à chercher de plus avant de l'installer.
        guard installPrepared == nil else { return phase = .available }
        phase = .checking
        updater?.checkForUpdates()
    }

    private func checkQuietly() {
        guard let updater, updater.automaticallyChecksForUpdates, !updater.sessionInProgress else { return }
        updater.checkForUpdatesInBackground()
    }

    func install() {
        guard isAvailable, canCheck else { return }
        if let installPrepared {
            phase = .restarting
            return installPrepared()
        }
        wantsInstall = true
        phase = .installing(0)
        // La recherche est refaite : on installe toujours la plus récente.
        updater?.checkForUpdates()
    }

    /// Depuis l'annonce, qui montre alors l'avancement.
    func installFromNotice() {
        install()
        announce(.ready, for: 600)
    }

    private func finish(_ phase: Phase) {
        wantsInstall = false
        self.phase = phase
        // L'annonce qui suivait l'avancement ne reste pas.
        if NoticeCenter.shared.current?.subject == Self.subject { announce(.ready, for: 8) }
    }

    /// Le détail de Sparkle, technique et en anglais, va au journal ; l'écran dit quoi faire.
    static func isOffline(_ error: any Error) -> Bool {
        var next: NSError? = error as NSError
        while let current = next {
            if current.domain == NSURLErrorDomain { return true }
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }

    // MARK: La nuit

    /// Une version préparée s'installe la nuit ; si le Mac dort toutes les nuits, on finit par la proposer.
    private func tendPrepared(at now: Date = Date()) {
        guard let installPrepared, !isBusy else { return }
        let clock = NotchClock.shared
        let isUsed = clock.countdown.isRunning || clock.stopwatch.isRunning || clock.pomodoro.countdown.isRunning
            || MusicManager.shared.isPlaying
        if choice == .night, Self.isQuietNight(at: now, idle: Self.idleTime, isUsed: isUsed) {
            phase = .restarting
            installPrepared()
        } else if now.timeIntervalSince(lastReminder) > Self.reminderDelay {
            announceReady(at: now)
        }
    }

    static func isQuietNight(at date: Date, idle: TimeInterval, isUsed: Bool) -> Bool {
        (1..<6).contains(Calendar.current.component(.hour, from: date)) && idle >= 15 * 60 && !isUsed
    }

    /// Depuis la dernière touche ou le dernier mouvement de souris.
    private static var idleTime: TimeInterval {
        CGEventType(rawValue: ~0).map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) } ?? 0
    }

    // MARK: Prévenir

    private static let subject = "update"

    private func announce(_ update: NotchNotice.Update, for duration: TimeInterval) {
        NoticeCenter.shared.announce(
            NotchNotice(subject: Self.subject, content: .update(update), priority: .update, duration: duration))
    }

    private func announceReady(at now: Date = Date()) {
        lastReminder = now
        announce(.ready, for: 14)
    }

    /// Au premier lancement d'une nouvelle version, quand quelqu'un est là pour la voir.
    private func announceIfUpdated() {
        let build = Self.currentBuild
        guard Defaults[.lastLaunchedBuild] != build else { return }
        Defaults[.lastLaunchedBuild] = build
        // Première installation : l'accueil suffit.
        guard !BoringViewCoordinator.shared.firstLaunch else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            while Self.idleTime > 30 { try? await Task.sleep(for: .seconds(5)) }
            announce(.installed, for: 10)
        }
    }

    #if DEBUG
    /// Pour les photos : montre un état sans rien chercher.
    func sample(_ phase: Phase, newVersion: String?) {
        self.phase = phase
        self.newVersion = newVersion
    }

    /// Pour l'essai complet : cherche puis installe, sans encoche.
    var isStarted: Bool { updater != nil }
    #endif
}

// MARK: - Ce que Sparkle raconte

extension SoftwareUpdate: SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

    func showUpdateFound(
        with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        newVersion = item.displayVersionString
        guard wantsInstall, !item.isInformationOnlyUpdate else {
            reply(.dismiss)
            phase = .available
            if !state.userInitiated { announceReady() }
            return
        }
        if state.stage != .notDownloaded { phase = .installing(Self.downloadShare) }
        reply(.install)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        newVersion = nil
        finish(.upToDate)
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        NSLog("Mise à jour : %@", "\(error)")
        finish(.failed(isOffline: Self.isOffline(error)))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedLength = 0
        receivedLength = 0
        phase = .installing(0)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) { expectedLength = expectedContentLength }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedLength += length
        guard expectedLength > 0 else { return }
        phase = .installing(Self.downloadShare * min(1, Double(receivedLength) / Double(expectedLength)))
    }

    func showDownloadDidStartExtractingUpdate() { phase = .installing(Self.downloadShare) }

    func showExtractionReceivedProgress(_ progress: Double) {
        phase = .installing(Self.downloadShare + (1 - Self.downloadShare) * min(1, max(0, progress)))
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        phase = .restarting
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        phase = .restarting
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }

    func dismissUpdateInstallation() {}
}

extension SoftwareUpdate: SPUUpdaterDelegate {
    /// Version téléchargée en silence, prête à remplacer celle-ci.
    func updater(
        _ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        newVersion = item.displayVersionString
        installPrepared = immediateInstallHandler
        lastReminder = Date()
        if wantsInstall {
            phase = .restarting
            immediateInstallHandler()
        } else {
            phase = .available
        }
        return true
    }

    /// Fin d'une recherche, quoi qu'il arrive : rien ne reste « en cours ».
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        guard isBusy, phase != .restarting else { return wantsInstall = false }
        finish(isAvailable ? .available : .idle)
    }
}
