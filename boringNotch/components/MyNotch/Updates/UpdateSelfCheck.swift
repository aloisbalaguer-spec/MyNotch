//
//  UpdateSelfCheck.swift
//  MyNotch
//
//  Contrôle des mises à jour, lancé par --notch-check (Debug seulement).
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkUpdateRules() {
        let notes = UpdateNote.parse("# Titre\n- Profils : une icône, parmi 24 : au choix.\n- Sans phrase\n\n texte")
        expect(
            notes == [
                UpdateNote(title: "Profils", text: "Une icône, parmi 24 : au choix."),
                UpdateNote(title: "Sans phrase", text: ""),
            ], "nouveautés lues ligne par ligne")

        func date(_ hour: Int) -> Date { Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: .now) ?? .now }
        expect(SoftwareUpdate.isQuietNight(at: date(3), idle: 1800, isUsed: false), "nuit, Mac inactif : installée")
        expect(!SoftwareUpdate.isQuietNight(at: date(3), idle: 60, isUsed: false), "nuit, quelqu'un au clavier : attend")
        expect(!SoftwareUpdate.isQuietNight(at: date(3), idle: 1800, isUsed: true), "nuit, minuteur ou musique : attend")
        expect(!SoftwareUpdate.isQuietNight(at: date(14), idle: 9000, isUsed: false), "en journée : attend")

        let cut = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        let wrapped = NSError(domain: "Sparkle", code: 2001, userInfo: [NSUnderlyingErrorKey: cut])
        expect(
            SoftwareUpdate.isOffline(wrapped) && !SoftwareUpdate.isOffline(NSError(domain: "Sparkle", code: 4005)),
            "panne de connexion reconnue")

        for size in checkSizes.map(\.size) {
            let frames = MosaicGrid.tiles.map { MosaicGrid.frame($0, in: size, isUpdateReady: true) }
            let isApart = frames.enumerated().allSatisfy { index, frame in
                frames.dropFirst(index + 1).allSatisfy { !$0.insetBy(dx: 1, dy: 1).intersects(frame) }
            }
            expect(
                isApart && frames.allSatisfy { CGRect(origin: .zero, size: size).contains($0) && $0.width > 50 },
                "tuile Général élargie : rien ne se touche (\(Int(size.width)))")
        }
    }

    /// Les écrans, sans rien chercher en ligne.
    static func checkUpdates() async {
        let update = SoftwareUpdate.shared
        let motion = SettingsMotion()
        update.sample(.idle, newVersion: nil)
        let (window, _) = await openSettings(motion, at: CGPoint(x: -6000, y: -4000))
        photo([window], "maj-accueil-rien")
        update.sample(.available, newVersion: "1.0.9")
        await pause(0.7)
        photo([window], "maj-accueil")

        // La tuile élargie garde ses trois gestes.
        window.ignoresMouseEvents = false
        let tile = MosaicGrid.frame(.general, in: window.frame.size)
        let middle = tile.midY
        await click(window, at: CGPoint(x: tile.minX + 50 - window.frame.width / 2, y: middle))
        await pause(0.6)
        expect(motion.isOpen && motion.page == .general, "tuile : « Général » ouvre Général")
        motion.close()
        await pause(0.7)
        await click(window, at: CGPoint(x: tile.minX + tile.width * 0.55 - window.frame.width / 2, y: middle))
        await pause(0.9)
        expect(motion.isOpen && motion.page == .updates, "tuile : la version ouvre sa page")

        let phases: [(String, SoftwareUpdate.Phase, String?)] = [
            ("prete", .available, "1.0.9"), ("telecharge", .installing(0.62), "1.0.9"), ("redemarre", .restarting, "1.0.9"),
            ("repos", .idle, nil), ("recherche", .checking, nil), ("a-jour", .upToDate, nil),
            ("echec", .failed(isOffline: true), nil),
        ]
        for (name, phase, version) in phases {
            update.sample(phase, newVersion: version)
            await pause(0.6)
            photo([window], "maj-page-\(name)")
        }
        update.sample(.upToDate, newVersion: nil)
        motion.isExpanded = true
        await pause(0.6)
        photo([window], "maj-page-nouveautes")
        window.orderOut(nil)
        window.contentView = nil
        update.sample(.available, newVersion: "1.0.10")
        for (name, size) in checkSizes {
            let (sized, _) = await openSettings(SettingsMotion(), at: CGPoint(x: -6000, y: -4000), size: size)
            photo([sized], "maj-taille-\(name)")
            sized.orderOut(nil)
            sized.contentView = nil
        }
        await checkUpdateNotices()
        update.sample(.idle, newVersion: nil)
    }

    private static func checkUpdateNotices() async {
        let update = SoftwareUpdate.shared, notices = NoticeCenter.shared
        let (vm, window, back) = notchStage()
        func announce(_ kind: NotchNotice.Update) {
            notices.announce(NotchNotice(subject: "update", content: .update(kind), priority: .update, duration: 20))
        }
        await pause(1)
        update.sample(.available, newVersion: "1.0.9")
        announce(.ready)
        await pause(1)
        photo([back, window], "maj-annonce")
        update.sample(.installing(0.62), newVersion: "1.0.9")
        await pause(0.5)
        photo([back, window], "maj-annonce-avance")
        update.sample(.failed(isOffline: false), newVersion: "1.0.9")
        await pause(0.5)
        photo([back, window], "maj-annonce-echec")
        update.sample(.available, newVersion: "1.0.9")
        await pause(0.4)
        vm.open(on: .weather)
        await pause(1.4)
        photo([back, window], "maj-ouverte")
        notices.dismiss()
        await pause(0.8)
        photo([back, window], "maj-point")
        vm.close()
        update.sample(.idle, newVersion: nil)
        await pause(0.8)
        announce(.installed)
        await pause(1)
        photo([back, window], "maj-fait")
        notices.dismiss()
        window.orderOut(nil)
        back.orderOut(nil)
    }

    /// Essai complet, demandé par son nom : cherche dans le flux de cette copie, installe, quitte.
    static func runUpdate(_ choice: UpdateChoice) async {
        let update = SoftwareUpdate.shared
        update.start()
        expect(update.isStarted, "recherche démarrée")
        update.choose(choice)
        // La nuit, la version se prépare en silence.
        if choice == .click { update.check() }
        for _ in 0..<300 where update.phase != .available { await pause(0.1) }
        expect(update.phase == .available, "version trouvée : \(update.newVersion ?? "aucune") (\(update.phase))")
        update.install()
        var last = update.phase
        for _ in 0..<1200 {
            if update.phase != last { print("phase \(update.phase)") }
            last = update.phase
            if case .failed = last { break }
            await pause(0.02)
        }
        expect(false, "l'app aurait dû être remplacée (\(update.phase))")
    }
}
#endif
