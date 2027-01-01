//
//  NoticeDropSelfCheck.swift
//  MyNotch
//
//  Contrôle des annonces en verre, sous l'encoche fermée (Debug seulement).
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkNoticeDrop() async {
        let frame = CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize)
        let back = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        let picture = UserDefaults.standard.string(forKey: "essaiFond").flatMap { NSImage(contentsOfFile: $0) }
        back.contentView = picture.map { NSHostingView(rootView: AnyView(Image(nsImage: $0).resizable())) }
            ?? NSHostingView(rootView: AnyView(CheckWallpaper()))
        let window = BoringNotchSkyLightWindow(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        for shown in [back, window] { shown.hasShadow = false; shown.orderFrontRegardless() }
        defer { for shown in [back, window] { shown.orderOut(nil) } }
        checkDropShape()
        sampleEvents()
        await pause(1)

        let isGlass = OpenNotchGlass.isSupported && Defaults[.openNotchGlass]
        let notices = NoticeCenter.shared
        let height = vm.closedNotchSize.height
        func brightness(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            snapshot([back, window]).map { brightness($0, x, y) } ?? -1
        }
        func brightness(_ image: CGImage, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let bitmap = NSBitmapImageRep(cgImage: image)
            let scale = CGFloat(bitmap.pixelsWide) / frame.width
            return bitmap.colorAt(x: Int((frame.midX - frame.minX + x) * scale), y: Int(y * scale))?
                .usingColorSpace(.sRGB)?.brightnessComponent ?? -1
        }
        @discardableResult
        func show(_ name: String, _ content: NotchNotice.Content) async -> [(Int, CGImage)] {
            while notices.current != nil { notices.dismiss() }
            await pause(0.5)
            notices.announce(NotchNotice(subject: name, content: content, priority: .timer, duration: 20))
            let shots = await film([back, window], "goutte-\(name)-arrive")
            for _ in 0..<4 { sampleMusic(); await pause(0.2) }
            photo([back, window], "goutte-\(name)")
            return shots
        }

        // Au démarrage, une vraie annonce (morceau en cours) peut déjà être là.
        photo([back, window], "goutte-depart")
        while notices.current != nil { notices.dismiss() }
        BoringViewCoordinator.shared.sneakPeek.show = false
        await pause(0.8)
        photo([back, window], "goutte-reference")
        let bare = brightness(-60, height + NoticeDrop.gap + 24)
        await show("ecouteurs", .line(icon: "airpodspro", tint: nil, title: "AirPods Pro", detail: .battery(80, isCharging: false)))
        await show("pluie", .line(icon: "cloud.rain.fill", tint: nil, title: "Pluie", detail: .text("dans 12 min")))
        if let event = CalendarManager.shared.events.dropFirst().first { await show("rendezvous", .event(event)) }
        let arrival = await show("minuteur", .timerEnd(.timer(minutes: 25)))
        // À 175 pt du centre : hors de l'encoche fermée, dans la carte.
        if isGlass {
            expect(brightness(-175, height / 2) > 0.2, "goutte : l'encoche ne s'élargit pas")
            let glass = brightness(-181, height + NoticeDrop.gap + 33)
            expect(glass > 0.12, "goutte : en verre (\(glass))")
        } else {
            expect(brightness(-175, height / 2) < 0.03, "sans verre : l'encoche s'agrandit, en noir")
        }

        // Le bouton « Arrêter », à droite de la carte.
        let button = isGlass ? CGPoint(x: 140, y: height + NoticeDrop.gap + 33) : CGPoint(x: 160, y: height + 27)
        await click(window, at: button, wait: 0)
        let departure = await film([back, window], "goutte-depart-aspire")
        await pause(0.6)
        if isGlass, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Au bord de la carte, le fond reste nu tant que la goutte est étroite.
            let edge = { (image: CGImage) in brightness(image, -181, height + NoticeDrop.gap + 33) }
            let empty = brightness(-181, height + NoticeDrop.gap + 33)
            let birth = arrival.filter { (60...180).contains($0.0) }.map { abs(edge($0.1) - empty) }
            expect(!birth.isEmpty && birth.allSatisfy { $0 < 0.01 }, "goutte : elle naît étroite, sans bulle derrière (\(birth))")
            expect(departure.contains { (170...300).contains($0.0) && abs(edge($0.1) - empty) < 0.01 }, "goutte : elle repart en se resserrant")
        }
        expect(notices.current == nil && vm.notchState == .closed, "annonce : le bouton répond, l'encoche reste fermée")

        await show("morceau", .track)
        let title = isGlass ? CGPoint(x: 0, y: height + NoticeDrop.gap + 24) : CGPoint(x: -150, y: height / 2)
        await click(window, at: title)
        expect(vm.notchState == .open && BoringViewCoordinator.shared.currentView == .music, "annonce : un clic ouvre son onglet")
        photo([back, window], "goutte-ouvre")
        vm.close()
        while notices.current != nil { notices.dismiss() }
        await pause(0.6)

        BoringViewCoordinator.shared.sneakPeek = .init(show: true, type: .volume, value: 0.62)
        await film([back, window], "goutte-volume-arrive")
        await pause(0.8)
        photo([back, window], "goutte-volume")
        BoringViewCoordinator.shared.sneakPeek = .init(show: true, type: .brightness, value: 0.4)
        await pause(0.5)
        photo([back, window], "goutte-luminosite")
        BoringViewCoordinator.shared.sneakPeek.show = false
        await pause(0.8)
        photo([back, window], "goutte-partie")
        let left = brightness(-60, height + NoticeDrop.gap + 24)
        expect(abs(left - bare) < 0.02, "goutte : disparaît sans trace (\(bare) puis \(left))")
    }

    /// Un vrai clic dans la fenêtre ; x depuis le centre, y depuis le haut.
    static func click(_ window: NSWindow, at point: CGPoint, wait: Double = 0.8) async {
        let place = CGPoint(x: window.frame.width / 2 + point.x, y: window.frame.height - point.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            if let event { window.sendEvent(event) }
            await pause(0.08)
        }
        await pause(wait)
    }

    /// Photos rapprochées d'un mouvement ; le nom porte le temps écoulé, en millisecondes.
    @discardableResult
    private static func film(_ windows: [NSWindow], _ name: String) async -> [(Int, CGImage)] {
        let start = ContinuousClock.now
        var shots: [(Int, CGImage)] = []
        while start.duration(to: .now) < .milliseconds(620) {
            await pause(0.02)
            let elapsed = Int(start.duration(to: .now) / .milliseconds(1))
            if let image = snapshot(windows) { shots.append((elapsed, image)) }
        }
        for (elapsed, image) in shots {
            save(image, "\(name)-\(String(format: "%03d", elapsed))")
        }
        return shots
    }

    /// Encoche ouverte : les annonces sous elle, et le passage d'un état à l'autre.
    /// La vraie encoche fermée, hors écran, devant un fond coloré.
    static func notchStage() -> (vm: BoringViewModel, window: NSWindow, back: NSWindow) {
        let frame = CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize)
        let back = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: CheckWallpaper())
        let window = BoringNotchSkyLightWindow(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        for shown in [back, window] { shown.hasShadow = false; shown.orderFrontRegardless() }
        return (vm, window, back)
    }

    static func checkUnderNotch() async {
        let (vm, window, back) = notchStage()
        defer { for shown in [back, window] { shown.orderOut(nil) } }
        let notices = NoticeCenter.shared
        func clear() async {
            while notices.current != nil { notices.dismiss() }
            BoringViewCoordinator.shared.sneakPeek.show = false
            await pause(0.6)
        }
        sampleMusic()
        sampleEvents()
        // Pris tout de suite : le vrai calendrier remplace les exemples.
        let sampleEvent = CalendarManager.shared.events.dropFirst().first
        await pause(1)
        vm.open(on: .weather)
        await pause(1)
        await clear()
        photo([back, window], "sous-reference")

        var samples: [(String, NotchNotice.Content)] = [
            ("pluie", .line(icon: "cloud.rain.fill", tint: nil, title: "Pluie", detail: .text("dans 12 min"))),
            ("minuteur", .timerEnd(.timer(minutes: 25))), ("morceau", .track),
        ]
        if let event = sampleEvent { samples.append(("rendezvous", .event(event))) }
        for (name, content) in samples {
            await clear()
            sampleMusic()
            notices.announce(NotchNotice(subject: name, content: content, priority: .timer, duration: 20))
            await film([back, window], "sous-\(name)-arrive")
            photo([back, window], "sous-\(name)")
        }
        notices.dismiss()
        await film([back, window], "sous-depart")
        await clear()
        BoringViewCoordinator.shared.sneakPeek = .init(show: true, type: .volume, value: 0.62)
        await film([back, window], "sous-volume-arrive")
        photo([back, window], "sous-volume")

        // Une annonce en cours quand l'encoche se ferme, puis s'ouvre.
        await clear()
        notices.announce(NotchNotice(subject: "minuteur", content: .timerEnd(.timer(minutes: 25)), priority: .timer, duration: 20))
        await pause(1)
        withAnimation(NotchTheme.openAnimation) { vm.close() }
        await film([back, window], "sous-ferme")
        await pause(0.5)
        withAnimation(NotchTheme.openAnimation) { vm.open(on: .weather) }
        await film([back, window], "sous-ouvre")
        expect(notices.current != nil, "annonce : elle survit à l'ouverture et à la fermeture")
        await pause(0.6)
        photo([back, window], "sous-rouvert")
        // « Arrêter », à droite de la bulle.
        let middle = vm.notchSize.height + GlassTabBar.gap + GlassTabBar.height / 2
        await click(window, at: CGPoint(x: 118, y: middle))
        expect(notices.current == nil && vm.notchState == .open, "encoche ouverte : le bouton de l'annonce répond")
        photo([back, window], "sous-arrete")

        // La souris sur les onglets : l'annonce attend, sans se perdre.
        if Defaults[.tabBarStyle] == .bottom {
            vm.close()
            await pause(0.6)
            GlassTabBar.isOpenForCheck = true
            vm.open(on: .weather)
            await pause(0.8)
            notices.announce(NotchNotice(subject: "attente", content: .timerEnd(.timer(minutes: 1)), priority: .timer, duration: 0.5))
            await pause(1.2)
            expect(notices.current != nil && notices.isHeld, "souris sur les onglets : l'annonce attend")
            photo([back, window], "sous-attente")
            GlassTabBar.isOpenForCheck = false
        }
        await clear()
        vm.close()
        await pause(0.5)
    }

    /// La forme elle-même : rien au départ, un seul morceau relié, deux à la rupture, puis la bulle exacte.
    static func checkDropShape() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 78), resting = AnyShape(RoundedRectangle(cornerRadius: 24))
        func path(_ progress: Double) -> Path { NoticeDropShape(progress: progress, gap: 12, resting: resting).path(in: rect) }
        func pieces(_ progress: Double) -> Int {
            var count = 0
            path(progress).forEach { if case .move = $0 { count += 1 } }
            return count
        }
        expect(path(0).isEmpty || path(0).boundingRect.maxY < 1.5, "goutte : rien ne dépasse au départ")
        expect(pieces(0.3) == 1 && path(0.3).boundingRect.minY < 1, "goutte : reliée à l'encoche")
        expect(pieces(0.55) == 2, "goutte : le filet casse")
        expect(path(1).boundingRect == CGRect(x: 0, y: 12, width: 400, height: 66), "goutte : bulle exacte à l'arrivée")
        let last = path(0.999).boundingRect
        expect(abs(last.width - 400) < 2 && abs(last.minY - 12) < 2 && abs(last.maxY - 78) < 2, "goutte : aucun saut à la fin")
    }
}
#endif
