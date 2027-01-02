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
            checkLayouts()
            checkNotices()
            checkNewRules()
            checkSnapRules()
            checkUpdateRules()
            checkFinanceRules()
            if runs("notch") { await checkNotch() }
            if runs("welcome") { await checkWelcome() }
            if runs("fluidity") { await checkFluidity() }
            if runs("opening") { await checkOpening() }
            if runs("settings") { await checkSettings() }
            if runs("sizes") { await photographSizes() }
            if runs("resize") { await checkResize() }
            if runs("icons") { await checkProfileIcons() }
            if runs("preview") { await checkPreviewAlignment() }
            if runs("search") { await checkSettingsSearch() }
            if runs("photos") { await photographSettings() }
            if runs("glass") { await checkOpenGlass() }
            if runs("drop") { await checkNoticeDrop() }
            if runs("under") { await checkUnderNotch() }
            if runs("extras") { await checkExtras() }
            if runs("finance") { await checkFinance() }
            if runs("updates") { await checkUpdates() }
            // Remplacent vraiment l'app : seulement si on les nomme, sur une copie.
            if CommandLine.arguments.contains("update-click") { await runUpdate(.click) }
            if CommandLine.arguments.contains("update-night") { await runUpdate(.night) }
            if runs("snap") { await checkSnap() }
            // Avec des réglages passés en argument, ils masqueraient ceux des profils.
            if runs("services") {
                await checkProfiles()
                checkSchedule()
                await checkServices()
            }
            print(failures == 0 ? "CHECK OK" : "CHECK ECHEC \(failures)")
            fflush(stdout)
            exit(failures == 0 ? 0 : 1)
        }
    }

    /// `--part notch|welcome|fluidity|settings|preview|search|photos|glass|extras|snap|services` : une seule partie, pour les lancer en même temps.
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
        expect([0, 24, 30, 37].map(menuBarHeight) == [30, 24, 30, 37], "barre annoncée à 0 -> hauteur normale")
        expect(opened(playing: true) == .music, "musique en lecture -> Musique")
        expect(opened(timing: true) == .timer, "minuteur en marche -> Temps")
        expect(opened(playing: true, timing: true) == .music, "musique avant le minuteur")
        expect(opened() == .calendar, "rien en lecture -> Calendrier")
        expect(opened([.music, .shelf]) == .music, "calendrier désactivé -> premier onglet")
        expect(opened(shelf: true) == .shelf, "étagère prioritaire si demandé")
        expect(opened(playing: true, last: true) == .shelf, "dernier onglet si demandé")

        expect(
            NotchViews.normalized([.shelf, .shelf])
                == [.shelf, .music, .calendar, .timer, .stopwatch, .weather, .bluetooth, .apps, .notes, .clipboard, .mac, .finance],
            "ordre complété et sans doublon")
        expect(
            NotchViews.available(order: [.shelf, .calendar], tools: .withPomodoro, hasMoney: true)
                == [.shelf, .calendar, .music, .timer, .weather, .bluetooth, .apps, .notes, .clipboard, .mac, .finance],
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
                let size = NotchMetrics.openSize(panel: panel, closedHeight: 38)
                expect(
                    size.width <= windowSize.width && size.height + bar.detachedHeight <= windowSize.height,
                    "fenêtre assez grande \(panel.rawValue)/\(bar.rawValue)")
            }
        }
    }

    private static func checkNotch() async {
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        let window = BoringNotchSkyLightWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        let host = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.contentView = host
        let back = NSWindow(
            contentRect: window.frame, styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: CheckWallpaper())
        back.orderFrontRegardless()
        window.orderFrontRegardless()

        await pause(1.2)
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
            shelf.add(sampleFiles())
            await pause(1.2)
            photo([back, window], "etagere-remplie")
            let actions = ShelfActions.shared
            if let first = shelf.items.first {
                for (product, name) in [(ShelfActions.Product.zip, "archive"), (.pdf, "PDF")] {
                    let before = shelf.items.count
                    await actions.make(product, from: [first])
                    expect(shelf.items.count == before + 1 && actions.problem == nil, "étagère : \(name) créé")
                }
            }
            vm.dropZoneTargeting = true
            await pause(0.7)
            photo([back, window], "destinations")
            // Comme après un vrai dépôt : l'encoche reste ouverte.
            vm.dropEvent = true
            vm.dropZoneTargeting = false
            await pause(0.5)
            shelf.items.forEach(shelf.remove)
            expect(shelf.isEmpty, "étagère remise à vide")
        }

        BoringViewCoordinator.shared.currentView = .calendar
        await pause(1)
        sampleEvents()
        await pause(0.4)
        photo([back, window], "calendrier")

        let clock = NotchClock.shared
        clock.startTimer(minutes: 25)
        clock.toggleStopwatch()
        clock.lap()
        clock.togglePomodoro()
        WeatherManager.shared.useSample()
        BluetoothManager.shared.update(BluetoothDevice.samples)
        for module in [NotchViews.music, .timer, .stopwatch, .weather, .bluetooth, .apps, .notes, .clipboard, .mac]
        where NotchViews.enabled.contains(module) {
            BoringViewCoordinator.shared.currentView = module
            if module == .music { sampleMusic() }
            await pause(1)
            photo([back, window], module.rawValue)
        }
        BoringViewCoordinator.shared.currentView = .weather
        await pause(0.8)
        for (hours, name) in [(6.0, "6h"), (11, "11h"), (18, "18h")] {
            WeatherScrub.shared.offset = hours
            await pause(0.3)
            photo([back, window], "weather-\(name)")
        }
        WeatherScrub.shared.offset = nil
        MusicManager.shared.syncedLyrics = [
            (0, "Première ligne chantée"), (80, "La ligne en cours, un peu plus longue"), (95, "Celle d'après"),
            (120, "Et la suivante"),
        ]
        BoringViewCoordinator.shared.currentView = .music
        sampleMusic()
        await pause(1)
        photo([back, window], "paroles")
        for tool in TimeTool.allCases where Defaults[.timeTools].tools.contains(tool) {
            Defaults[.currentTimeTool] = tool
            BoringViewCoordinator.shared.currentView = .timer
            await pause(0.8)
            photo([back, window], "temps-\(tool.rawValue)")
        }
        NoticeCenter.shared.line(
            "essai-ouvert", icon: "airpodspro", title: "AirPods Pro", detail: .battery(80, isCharging: false), for: 1)
        await pause(0.7)
        photo([back, window], "annonce-ouverte")
        await pause(1)

        vm.close()
        await pause(1)
        photo([back, window], "referme")
        let notices = NoticeCenter.shared
        let samples: [(String, NotchNotice.Content)] = [
            ("ligne", .line(icon: "airpodspro", tint: nil, title: "AirPods Pro", detail: .battery(80, isCharging: false))),
            ("morceau", .track), ("minuteur", .timerEnd(.timer(minutes: 25))),
            ("pause", .timerEnd(.pomodoro(isBreak: true, minutes: 5))),
        ] + (CalendarManager.shared.events.first.map { [("rendez-vous", .event($0))] } ?? [])
        for (name, content) in samples {
            notices.announce(NotchNotice(subject: "essai", content: content, priority: .timer, duration: 1.1))
            await pause(0.8)
            photo([back, window], "annonce-\(name)")
            await pause(0.8)
            expect(notices.current?.subject != "essai", "annonce retirée : \(name)")
        }
        BoringViewCoordinator.shared.toggleSneakPeek(status: true, type: .volume, duration: 1, value: 0.6)
        await pause(0.7)
        photo([back, window], "volume")
        await pause(1)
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

    /// Photo de nos propres fenêtres telles que macOS les compose : la seule façon de voir le vrai verre.
    static func photo(_ windows: [NSWindow], _ name: String) {
        guard let image = snapshot(windows) else { return expect(false, "photo \(name)") }
        save(image, name)
    }

    static func save(_ image: CGImage, _ name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "notch-\(ProcessInfo.processInfo.processIdentifier)-\(name).png")
        do {
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
            print("image", url.path)
        } catch {
            expect(false, "photo \(name) : \(error.localizedDescription)")
        }
    }

    static func snapshot(_ windows: [NSWindow]) -> CGImage? {
        typealias Shot = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return nil }
        let ids = windows.reversed().map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
        return ids.withUnsafeBufferPointer {
            CFArrayCreate(nil, UnsafeMutablePointer(mutating: $0.baseAddress), $0.count, nil)
        }.flatMap { unsafeBitCast(symbol, to: Shot.self)(.null, $0, 0)?.takeRetainedValue() }
    }

    /// Cinq images de couleur, écrites dans le dossier temporaire de l'app.
    static func sampleFiles() -> [ShelfItem] {
        let colors: [NSColor] = [.systemOrange, .systemTeal, .systemPink, .systemIndigo, .systemGreen]
        return colors.enumerated().compactMap { index, color in
            let size = CGSize(width: index % 2 == 0 ? 300 : 200, height: index % 2 == 0 ? 200 : 280)
            let image = NSImage(size: size, flipped: false) { rect in
                NSGradient(starting: color, ending: .black)?.draw(in: rect, angle: -60)
                return true
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Essai \(index + 1).png")
            guard let tiff = image.tiffRepresentation,
                let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
                (try? png.write(to: url)) != nil, let bookmark = try? Bookmark(url: url)
            else { return nil }
            return ShelfItem(kind: .file(bookmark: bookmark.data), isTemporary: true)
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

/// Un fond d'écran coloré : sans lui, on ne verrait pas ce que le verre laisse passer.
struct CheckWallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.orange, .pink, .indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(0..<16, id: \.self) { _ in
                    Text(verbatim: "Du texte derrière la barre pour juger la transparence du verre, ligne après ligne.")
                }
            }
            .font(.system(size: 15, weight: .medium))
        }
    }
}
#endif
