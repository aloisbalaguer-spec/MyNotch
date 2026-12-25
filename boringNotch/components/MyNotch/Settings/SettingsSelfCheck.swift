//
//  SettingsSelfCheck.swift
//  MyNotch
//
//  Contrôle des réglages et des profils, lancé par --notch-check (Debug seulement).
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkSettings() async {
        BoringViewCoordinator.shared.currentView = NotchViews.enabled.first ?? .music
        let motion = SettingsMotion()
        let size = CGSize(width: 900, height: 720)
        let window = NSWindow(
            contentRect: CGRect(origin: NSScreen.main?.visibleFrame.origin ?? .zero, size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        // À l'écran mais invisible : macOS n'anime pas une fenêtre placée hors écran.
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        let host = NSHostingView(rootView: SettingsView(motion: motion))
        window.contentView = host
        window.orderFrontRegardless()
        await pause(1.2)
        sampleMusic()
        sampleEvents()
        await pause(0.4)

        let index = SettingsPage.allCases.firstIndex(of: .content) ?? 0
        expect(abs(motion.progress.value - CGFloat(index)) < 0.01, "réglages ouverts sur Contenu")
        save(host, "reglages-content")
        await checkResize(host)
        await checkSections(motion, host)

        checkWheel(motion)
        await pause(0.8)

        for page in SettingsPage.allCases where page != .content {
            motion.page = page
            await pause(0.6)
            let position = CGFloat(SettingsPage.allCases.firstIndex(of: page) ?? 0)
            expect(abs(motion.progress.value - position) < 0.01, "page \(page.rawValue) atteinte")
            save(host, "reglages-\(page.rawValue)")
            let scroll = motion.scroll(page)
            guard scroll.remaining > 1 else { continue }
            scroll.scroller.follow(-5000)
            await pause(1)
            expect(scroll.remaining < 1, "page \(page.rawValue) défile jusqu'en bas")
            save(host, "reglages-\(page.rawValue)-bas")
        }
        window.orderOut(nil)
        await checkWindow()
    }

    /// La vraie fenêtre : ouverte, fermée (contenu libéré), rouverte.
    private static func checkWindow() async {
        let controller = SettingsWindowController.shared
        guard let window = controller.window else { return expect(false, "fenêtre de réglages") }
        window.alphaValue = 0
        for turn in 1...2 {
            controller.showWindow()
            await pause(0.8)
            expect(window.isVisible && window.contentView is NSHostingView<SettingsView>, "fenêtre ouverte \(turn)")
            if turn == 1, let frame = window.contentView?.superview { save(frame, "reglages-fenetre") }
            window.performClose(nil)
            await pause(0.3)
            expect(!window.isVisible && window.contentView == nil, "fenêtre fermée et libérée \(turn)")
        }
        window.alphaValue = 1
    }

    /// Un geste vertical va au défilement choisi, un geste horizontal reste au système.
    private static func checkWheel(_ motion: SettingsMotion) {
        let monitor = SettingsWheelMonitor.Coordinator()
        func isTaken(dx: Int32, dy: Int32) -> Bool? {
            CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0
            ).flatMap(NSEvent.init(cgEvent:)).map { monitor.handle($0, motion: motion) == nil }
        }
        expect(
            isTaken(dx: 0, dy: -30) == (Defaults[.settingsSoftness] == .damped), "geste vertical bien aiguillé")
        expect(isTaken(dx: -30, dy: 4) == false, "geste horizontal laissé au système")
    }

    /// Changer la taille ou les onglets de l'encoche déplace aussi tout ce qui est sous l'aperçu.
    private static func checkResize(_ host: NSView) async {
        let panel = Defaults[.panelSize], bar = Defaults[.tabBarStyle]
        for (index, choice) in [(PanelSize.large, TabBarStyle.names), (.compact, .icons)].enumerated() {
            Defaults[.panelSize] = choice.0
            Defaults[.tabBarStyle] = choice.1
            await pause(0.8)
            save(host, "reglages-taille-\(index)")
        }
        Defaults[.panelSize] = panel
        Defaults[.tabBarStyle] = bar
        await pause(0.8)
    }

    private static func checkSections(_ motion: SettingsMotion, _ host: NSView) async {
        let scroll = motion.scroll(.content)
        expect(scroll.scroller.scrollView != nil, "défilement vertical trouvé")

        // Défilement amorti : progressif, sans jamais dépasser ni revenir.
        scroll.scroller.follow(-300)
        var offsets: [CGFloat] = []
        for _ in 0..<50 {
            await pause(1.0 / 60)
            offsets.append(scroll.offset.rounded())
        }
        print("amorti :", offsets)
        expect(offsets.contains { $0 > 10 && $0 < 290 }, "défilement progressif")
        expect(abs(scroll.offset - 300) < 1, "défilement arrivé où le doigt l'a demandé")
        expect(zip(offsets, offsets.dropFirst()).allSatisfy { $0 <= $1 + 1 }, "défilement sans rebond")
        save(host, "reglages-content-defile")

        let openHeight = NotchMetrics.openSize(
            panel: Defaults[.panelSize], tabBar: Defaults[.tabBarStyle],
            closedHeight: getClosedNotchSize(screenUUID: NSScreen.main?.displayUUID).height
        ).height
        for module in NotchViews.enabled.reversed() {
            BoringViewCoordinator.shared.currentView = module
            motion.show(module, openHeight: openHeight, reduceMotion: false)
            await pause(1)
            expect(
                BoringViewCoordinator.shared.currentView == module, "rubrique \(module.rawValue) gardée")
            let top = (scroll.sectionTops[module] ?? 0) - scroll.offset
            expect(top >= -1 && top < scroll.viewportHeight - 60, "rubrique \(module.rawValue) visible")
            let preview = horizontalScrolls(in: host).last
            let page = (preview?.contentView.bounds.minX ?? 0) / max(1, preview?.contentView.bounds.width ?? 1)
            expect(
                abs(page - CGFloat(NotchViews.enabled.firstIndex(of: module) ?? 0)) < 0.01,
                "aperçu sur \(module.rawValue)")
            save(host, "reglages-rubrique-\(module.rawValue)")
        }
    }

    /// Change vraiment de profil, puis remet tous les réglages comme avant.
    static func checkProfiles() async {
        let store = UserDefaults.standard
        let before = store.persistentDomain(forName: bundleIdentifier) ?? [:]
        defer { store.setPersistentDomain(before, forName: bundleIdentifier) }

        Defaults.reset(.notchProfiles, .activeProfileID)
        Defaults[.showMusic] = true
        Defaults[.panelSize] = .large
        Defaults[.notchAccent] = .rose

        NotchProfiles.activate("class")
        expect(!Defaults[.showMusic] && Defaults[.notchAccent] == .sage, "profil Cours appliqué")
        expect(Defaults[.panelSize] == .regular, "réglage absent du profil -> valeur d'origine")
        expect(BoringViewCoordinator.shared.currentView != .music, "onglet retiré -> autre onglet")

        Defaults[.panelSize] = .compact
        NotchProfiles.activate("everyday")
        expect(
            Defaults[.showMusic] && Defaults[.panelSize] == .large && Defaults[.notchAccent] == .rose,
            "retour au profil Quotidien intact")
        NotchProfiles.activate("class")
        expect(Defaults[.panelSize] == .compact, "changement gardé dans le profil Cours")

        NotchProfiles.duplicateActive()
        let copy = Defaults[.activeProfileID]
        expect(Defaults[.notchProfiles].count == 4 && copy != "class", "profil dupliqué et actif")
        expect(Defaults[.panelSize] == .compact, "la copie a les mêmes réglages")
        NotchProfiles.delete(copy)
        expect(Defaults[.notchProfiles].count == 4, "profil actif non supprimable")
        NotchProfiles.activateNext()
        expect(Defaults[.activeProfileID] == "everyday", "après le dernier, retour au premier")
        NotchProfiles.delete(copy)
        expect(Defaults[.notchProfiles].count == 3, "profil supprimé")

        Defaults[.notchProfiles] = Defaults[.notchProfiles].map {
            $0.id == "evening"
                ? NotchProfile(id: $0.id, name: $0.name, icon: $0.icon, settings: Data([1, 2, 3])) : $0
        }
        NotchProfiles.activate("evening")
        expect(Defaults[.activeProfileID] == "everyday", "profil illisible : rien ne change")
    }
}
#endif
