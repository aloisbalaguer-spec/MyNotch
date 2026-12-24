//
//  NotchSelfCheck.swift
//  MyNotch
//
//  Contrôle exécutable (Debug seulement) : MyNotch --notch-check [-cléDeRéglage valeur …]
//  Affiche la vraie encoche hors écran avec des données d'exemple, vérifie sa géométrie et
//  enregistre des images dans le dossier temporaire de l'app. Les réglages modifiés pour l'essai sont remis à la fin.
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

@MainActor
enum NotchSelfCheck {
    static var isRequested: Bool { CommandLine.arguments.contains("--notch-check") }

    private static var failures = 0

    static func run() {
        // Chaque ligne part tout de suite : en cas de blocage, on voit où.
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            checkRules()
            checkTime()
            checkReports()
            if runs("notch") { await checkNotch() }
            if runs("settings") { await checkSettings() }
            // Avec des réglages passés en argument, ils masqueraient ceux des profils.
            if runs("services") {
                await checkProfiles()
                await checkServices()
            }
            print(failures == 0 ? "CHECK OK" : "CHECK ECHEC \(failures)")
            fflush(stdout)
            exit(failures == 0 ? 0 : 1)
        }
    }

    /// `--part notch|settings|services` : une seule partie, pour les lancer en même temps.
    private static func runs(_ part: String) -> Bool {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--part"), index + 1 < arguments.count else { return true }
        return arguments[index + 1] == part
    }

    static func expect(_ condition: Bool, _ name: String) {
        print("\(condition ? "ok   " : "ECHEC") \(name)")
        if !condition { failures += 1 }
    }

    private static func checkRules() {
        func opened(
            _ modules: [NotchViews] = NotchViews.allCases, playing: Bool = false, shelf: Bool = false,
            last: Bool = false, timing: Bool = false
        ) -> NotchViews {
            .contextual(
                enabled: modules, current: .shelf, isPlaying: playing, isTiming: timing, prefersShelf: shelf,
                remembersLast: last)
        }
        expect(opened(playing: true) == .music, "musique en lecture -> Musique")
        expect(opened(timing: true) == .timer, "minuteur en marche -> Temps")
        expect(opened(playing: true, timing: true) == .music, "musique avant le minuteur")
        expect(opened() == .calendar, "rien en lecture -> Calendrier")
        expect(opened([.music, .shelf]) == .music, "calendrier désactivé -> premier onglet")
        expect(opened(shelf: true) == .shelf, "étagère prioritaire si demandé")
        expect(opened(playing: true, last: true) == .shelf, "dernier onglet si demandé")

        expect(
            NotchViews.normalized([.shelf, .shelf])
                == [.shelf, .music, .calendar, .timer, .stopwatch, .weather, .bluetooth],
            "ordre complété et sans doublon")
        expect(
            NotchViews.available(order: [.shelf, .calendar], tools: .withPomodoro)
                == [.shelf, .calendar, .music, .timer, .weather, .bluetooth],
            "ordre choisi respecté, chrono dans l'onglet Temps")
        expect(
            NotchViews.available(order: [], tools: .separate).contains(.stopwatch), "chrono séparé si demandé")
        expect(NotchProfiles.uniqueName("Cours", among: ["Cours", "Cours 2"]) == "Cours 3", "nom de copie libre")

        let sides = MusicControls.sides(of: [.favorite, .none, .previous, .playPause, .next])
        expect(sides.left == [.favorite, .previous] && sides.right == [.next], "boutons répartis autour de lecture")
        let noPlay = MusicControls.sides(of: [.previous, .next])
        expect(noPlay.left == [.previous] && noPlay.right == [.next], "lecture absente du choix : reste au centre")
        for panel in PanelSize.allCases {
            for bar in TabBarStyle.allCases {
                let size = NotchMetrics.openSize(panel: panel, tabBar: bar, closedHeight: 38)
                expect(
                    size.width <= windowSize.width && size.height <= windowSize.height,
                    "fenêtre assez grande \(panel.rawValue)/\(bar.rawValue)")
            }
        }
    }

    private static func checkNotch() async {
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = .clear
        let host = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.contentView = host
        window.orderFrontRegardless()

        await pause(1.2)
        // L'accueil du premier lancement refermerait l'encoche pendant le contrôle.
        BoringViewCoordinator.shared.helloAnimationRunning = false
        sampleMusic()
        await pause(0.8)
        save(host, "ferme")

        vm.open(on: .music)
        await pause(0.15)
        save(host, "ouverture")
        await pause(1)
        sampleMusic()
        sampleEvents()
        await pause(0.4)
        save(host, "musique")

        guard let pager = horizontalScroll(in: host) else {
            return expect(false, "défilement horizontal trouvé")
        }
        let width = pager.contentView.bounds.width
        let pages = CGFloat(NotchViews.enabled.count)
        expect(
            abs((pager.documentView?.frame.width ?? 0) - width * pages) < 1,
            "chaque page a exactement la largeur du panneau")

        // Milieu d'un geste : la pastille doit être entre les deux onglets.
        pager.contentView.scroll(to: CGPoint(x: width / 2, y: 0))
        pager.reflectScrolledClipView(pager.contentView)
        await pause(0.1)
        save(host, "mi-geste")

        let first = NotchViews.enabled.first ?? .music, final = NotchViews.enabled.last ?? .shelf
        BoringViewCoordinator.shared.currentView = first
        pager.contentView.scroll(to: .zero)
        await pause(0.5)

        // Clic sur un onglet : le défilement doit passer par des positions intermédiaires.
        BoringViewCoordinator.shared.currentView = final
        var offsets: [CGFloat] = []
        for _ in 0..<40 {
            await pause(1.0 / 60)
            offsets.append((pager.contentView.bounds.minX / width * 100).rounded() / 100)
        }
        await pause(0.4)
        print("clic :", offsets)
        let last = pages - 1
        expect(offsets.contains { $0 > 0.1 && $0 < last - 0.1 }, "le clic fait glisser les pages")
        expect(abs(pager.contentView.bounds.minX / width - last) < 0.01, "le clic arrive sur l'onglet")
        expect(zip(offsets, offsets.dropFirst()).allSatisfy { $0 <= $1 + 0.01 }, "aucun rebond")
        BoringViewCoordinator.shared.currentView = .shelf
        await pause(0.6)
        save(host, "etagere")

        // Étagère remplie : seulement si elle est vide, puis remise à vide.
        let shelf = ShelfStateViewModel.shared
        if shelf.isEmpty {
            shelf.add((1...6).compactMap { URL(string: "https://example.com/\($0)") }
                .map { ShelfItem(kind: .link(url: $0), isTemporary: false) })
            await pause(0.6)
            save(host, "etagere-remplie")
            shelf.items.forEach(shelf.remove)
            expect(shelf.isEmpty, "étagère remise à vide")
        }

        BoringViewCoordinator.shared.currentView = .calendar
        await pause(1)
        sampleEvents()
        await pause(0.4)
        save(host, "calendrier")

        let clock = NotchClock.shared
        clock.startTimer(minutes: 25)
        clock.toggleStopwatch()
        clock.lap()
        clock.togglePomodoro()
        for module in [NotchViews.timer, .stopwatch, .weather, .bluetooth]
        where NotchViews.enabled.contains(module) {
            BoringViewCoordinator.shared.currentView = module
            await pause(0.7)
            save(host, module.rawValue)
        }

        vm.close()
        await pause(1)
        save(host, "referme")
        BoringViewCoordinator.shared.announce(
            NotchNotice(icon: "bell.fill", title: "Minuteur", detail: "Terminé"), for: 1)
        await pause(0.7)
        save(host, "annonce")
        await pause(1)
        expect(BoringViewCoordinator.shared.notice == nil, "annonce retirée")
        vm.open(on: .calendar)
        await pause(0.8)
        if let pager = horizontalScroll(in: host) {
            let page = pager.contentView.bounds.minX / max(1, pager.contentView.bounds.width)
            let expected = NotchViews.enabled.firstIndex(of: .calendar) ?? 0
            expect(abs(page - CGFloat(expected)) < 0.01, "ouverture directe sur Calendrier")
        }
    }

    static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    static func horizontalScroll(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView,
            (scroll.documentView?.frame.width ?? 0) > scroll.contentView.bounds.width + 1
        {
            return scroll
        }
        return view.subviews.lazy.compactMap(horizontalScroll).first
    }

    static func horizontalScrolls(in view: NSView) -> [NSScrollView] {
        let nested = view.subviews.flatMap(horizontalScrolls)
        guard let scroll = view as? NSScrollView,
            (scroll.documentView?.frame.width ?? 0) > scroll.contentView.bounds.width + 1
        else { return nested }
        return [scroll] + nested
    }

    /// Attention : `cacheDisplay` ignore la teinte de certains symboles (minuteur, chrono), blancs sur
    /// ces images mais justes à l'écran.
    static func save(_ view: NSView, _ name: String) {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return expect(false, "image \(name)")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("notch-\(ProcessInfo.processInfo.processIdentifier)-\(name).png")
        do {
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
            print("image", url.path)
        } catch {
            expect(false, "image \(name) : \(error.localizedDescription)")
        }
    }

    static func sampleMusic() {
        let music = MusicManager.shared
        music.songTitle = "Titre du morceau"
        music.artistName = "Artiste"
        music.album = "Album"
        music.songDuration = 222
        music.elapsedTime = 84
        music.timestampDate = Date()
        music.isPlaying = true
        music.isPlayerIdle = false
        music.canFavoriteTrack = true
        music.albumArt = NSImage(size: CGSize(width: 256, height: 256), flipped: false) { rect in
            NSGradient(colors: [.systemOrange, .systemPink, .systemIndigo])?.draw(in: rect, angle: -50)
            return true
        }
    }

    static func sampleEvents() {
        let calendar = CalendarModel(
            id: "exemple", account: "", title: "Études", color: .systemTeal, isSubscribed: false,
            isReminder: false)
        func event(_ id: String, _ title: String, hours: Double, place: String?) -> EventModel {
            let start = Date().addingTimeInterval(hours * 3600)
            return EventModel(
                id: id, start: start, end: start.addingTimeInterval(5400), title: title,
                location: place, notes: nil, url: nil, isAllDay: false, type: .event(.accepted),
                calendar: calendar, participants: [], timeZone: nil, hasRecurrenceRules: false,
                priority: nil)
        }
        CalendarManager.shared.events = [
            event("1", "Révision projet", hours: 1, place: "Bibliothèque"),
            event("2", "Appel équipe", hours: 3, place: "Visio"),
            event("3", "Dîner", hours: 5, place: nil),
        ]
    }
}
#endif
