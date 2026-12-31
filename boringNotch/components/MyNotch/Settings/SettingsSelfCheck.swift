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

@MainActor @Observable
private final class PickedIcon {
    var icon = "book.fill"
}

private struct PickedIconView: View {
    let picked: PickedIcon

    var body: some View {
        ProfileIconPicker(icon: picked.icon) { picked.icon = $0 }
            .tint(NotchAccent.glacier.color).environment(\.notchAccent, NotchAccent.glacier.color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension NotchSelfCheck {
    private static let checkSize = CGSize(width: 900, height: 720)

    private static func openSettings(
        _ motion: SettingsMotion, at origin: CGPoint? = nil, size: CGSize = checkSize
    ) async -> (NSWindow, NSView) {
        BoringViewCoordinator.shared.currentView = NotchViews.enabled.first ?? .music
        let window = NSWindow(
            contentRect: CGRect(origin: origin ?? NSScreen.main?.visibleFrame.origin ?? .zero, size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        // À l'écran mais invisible : macOS n'anime pas toujours une fenêtre placée hors écran.
        window.alphaValue = origin == nil ? 0 : 1
        window.ignoresMouseEvents = true
        let host = NSHostingView(rootView: SettingsView(motion: motion))
        window.contentView = host
        window.orderFrontRegardless()
        await pause(1.2)
        sampleMusic()
        sampleEvents()
        await pause(0.4)
        return (window, host)
    }

    /// La plus petite fenêtre, l'ancienne plus petite, celle d'origine, un MacBook en plein écran et un grand écran.
    static let checkSizes: [(name: String, size: CGSize)] = [
        ("mini", SettingsScale.minimumWindow), ("petite", CGSize(width: 820, height: 560)), ("normal", checkSize), ("large", CGSize(width: 1470, height: 900)),
        ("geant", CGSize(width: 1920, height: 1080)),
    ]

    /// Agrandie puis remise à sa taille, la fenêtre retrouve exactement son affichage.
    static func checkResize() async {
        let motion = SettingsMotion()
        let (window, host) = await openSettings(motion, at: CGPoint(x: -6000, y: -4000))
        // Posé dans une vue simple, comme dans la vraie fenêtre.
        (host as? NSHostingView<SettingsView>)?.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        let content = NSView(frame: CGRect(origin: .zero, size: checkSize))
        window.contentView = content
        host.frame = content.bounds
        content.addSubview(host)
        let origin = window.frame.origin
        for page in [nil, SettingsPage.profiles] {
            let name = page?.id ?? "accueil"
            if let page { motion.open(page) }
            await pause(0.8)
            let before = snapshot([window])
            photo([window], "taille-\(name)-1")
            window.setFrame(CGRect(origin: origin, size: CGSize(width: 1470, height: 900)), display: true)
            await pause(0.8)
            photo([window], "taille-\(name)-2")
            window.setFrame(CGRect(origin: origin, size: checkSize), display: true)
            await pause(0.8)
            photo([window], "taille-\(name)-3")
            let gap = difference(before, snapshot([window]))
            expect(gap < 0.01, "réglages remis à leur taille : \(name) (\(gap))")
        }
        window.orderOut(nil)
        window.contentView = nil
    }

    /// La bulle s'ouvre au clic, montre toutes les icônes, et un clic en choisit une. Sans toucher aux vrais profils.
    static func checkProfileIcons() async {
        for icon in ProfileIcon.all {
            expect(NSImage(systemSymbolName: icon.id, accessibilityDescription: nil) != nil, "icône connue : \(icon.id)")
        }
        expect(Set(ProfileIcon.all.map(\.id)).count == 24, "24 icônes différentes")
        for scale in [1, SettingsScale.maximum] {
            let picked = PickedIcon()
            let window = NSWindow(
                contentRect: CGRect(x: 200, y: 300, width: 500, height: 300), styleMask: .titled, backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = NSHostingView(rootView: PickedIconView(picked: picked).environment(\.settingsScale, scale))
            window.orderFrontRegardless()
            await pause(0.6)
            let others = Set(NSApp.windows.map(\.windowNumber))
            await click(window, at: CGPoint(x: 0, y: window.frame.height - 150))
            guard let bubble = NSApp.windows.first(where: { !others.contains($0.windowNumber) && $0.isVisible }) else {
                expect(false, "bulle ouverte (\(scale))")
                window.orderOut(nil)
                continue
            }
            photo([bubble], "icones-\(scale)")
            // L'avion : deuxième rangée, deuxième colonne. Compté depuis le bas : la flèche est en haut.
            let step = (ProfileIconGrid.cell + ProfileIconGrid.gap) * scale
            let bottom = ProfileIconGrid.inset * scale + step + ProfileIconGrid.cell * scale / 2
            await click(bubble, at: CGPoint(x: -2.5 * step, y: bubble.frame.height - bottom))
            expect(picked.icon == "airplane", "icône choisie d'un clic (\(scale)) : \(picked.icon)")
            expect(!bubble.isVisible, "bulle refermée après le choix (\(scale))")
            window.orderOut(nil)
        }
    }

    /// Écart moyen entre deux photos, de 0 (identiques) à 1.
    private static func difference(_ first: CGImage?, _ second: CGImage?) -> Double {
        func grays(_ image: CGImage?) -> [UInt8] {
            let side = 200
            var pixels = [UInt8](repeating: 0, count: side * side)
            guard let image, let context = CGContext(
                data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return [] }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return pixels
        }
        let (a, b) = (grays(first), grays(second))
        guard !a.isEmpty, a.count == b.count else { return 1 }
        return zip(a, b).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(a.count) / 255
    }

    /// Les mêmes pages à toutes les tailles de fenêtre.
    static func photographSizes() async {
        for (name, size) in checkSizes {
            let motion = SettingsMotion()
            let (window, _) = await openSettings(motion, at: CGPoint(x: -6000, y: -4000), size: size)
            photo([window], "\(name)-accueil")
            for page in [SettingsPage.module(.music), .closed, .alerts, .profiles] {
                if case .module(let module) = page { SettingsView.show(module) }
                motion.open(page)
                await pause(0.8)
                photo([window], "\(name)-\(page.id)")
                if name == "geant", page == .closed { await checkEnlargedSwitch(window) }
                motion.close()
                await pause(0.5)
            }
            // Les pages les plus chargées, dépliées, aux deux extrêmes.
            for page in [SettingsPage.module(.timer), .module(.weather), .gestures, .general]
            where name == "mini" || name == "geant" {
                motion.open(page, isExpanded: true)
                await pause(0.8)
                photo([window], "\(name)-\(page.id)-haut")
                motion.scroll.scroller.jump(to: 9000)
                await pause(0.4)
                photo([window], "\(name)-\(page.id)-bas")
                motion.close()
                await pause(0.5)
            }
            window.orderOut(nil)
            window.contentView = nil
        }
    }

    /// Le bord gauche d'un interrupteur agrandi répond au clic : il est hors de sa taille d'origine.
    private static func checkEnlargedSwitch(_ window: NSWindow) async {
        let before = Defaults[.closedNotchAdapts]
        let point = CGPoint(x: 1476, y: 1080 - 574)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }
        window.ignoresMouseEvents = false
        // Relâché d'avance : un contrôle AppKit attend cet événement dans la file.
        if let up = event(.leftMouseUp) { NSApp.postEvent(up, atStart: false) }
        if let down = event(.leftMouseDown) { window.sendEvent(down) }
        await pause(0.5)
        expect(Defaults[.closedNotchAdapts] != before, "interrupteur agrandi cliquable jusqu'au bord")
        Defaults[.closedNotchAdapts] = before
        window.ignoresMouseEvents = true
        await pause(0.4)
    }

    /// Hors écran : le vrai verre n'apparaît que sur une photo de fenêtre visible.
    static func photographSettings() async {
        let motion = SettingsMotion()
        let (window, _) = await openSettings(motion, at: CGPoint(x: -4000, y: -4000))
        photo([window], "accueil")
        for page in SettingsPage.allCases {
            if case .module(let module) = page { SettingsView.show(module) }
            motion.open(page)
            await pause(0.9)
            photo([window], page.id)
            motion.close()
            await pause(0.6)
        }
        motion.open(.module(.weather))
        await pause(0.16)
        photo([window], "ouverture")
        await pause(0.7)
        motion.isExpanded = true
        await pause(0.5)
        motion.scroll.scroller.jump(to: 400)
        await pause(0.4)
        photo([window], "defile")
        motion.open(.general, row: "Quit MyNotch", isExpanded: true)
        await pause(1.9)
        photo([window], "ligne")
        motion.isSearching = true
        await pause(0.5)
        photo([window], "recherche")
        window.orderOut(nil)
    }

    /// L'aperçu de l'accueil ne s'arrête jamais entre deux onglets, même ouvert plusieurs fois de suite.
    static func checkPreviewAlignment() async {
        for turn in 1...8 {
            let (window, host) = await openSettings(SettingsMotion(), at: turn > 4 ? CGPoint(x: -4000, y: -4000) : nil)
            // Rétréci, un défilement natif dérive : l'aperçu ne doit pas en avoir pour ses onglets.
            let pagers = horizontalScrolls(in: host).filter {
                ($0.documentView?.frame.width ?? 0) > $0.contentView.bounds.width * 1.5
            }
            expect(pagers.isEmpty, "aperçu sans défilement natif \(turn)")
            if turn == 5 { photo([window], "apercu") }
            window.orderOut(nil)
            window.contentView = nil
        }
    }

    static func checkSettingsSearch() async {
        checkSearch()
        let motion = SettingsMotion()
        let (window, _) = await openSettings(motion)
        await checkTargets(motion)
        await checkPageShown(motion)
        window.orderOut(nil)
    }

    /// Refermer puis ouvrir une autre page montre bien la nouvelle, pas la précédente.
    private static func checkPageShown(_ motion: SettingsMotion) async {
        let common = ["Color", "Details shown"]
        for page in SettingsPage.allCases + SettingsPage.allCases.reversed() {
            guard let entry = SettingsEntry.all.first(where: { $0.page == page && !common.contains($0.key) }) else {
                expect(false, "réglage propre à \(page.id)")
                continue
            }
            motion.open(page, row: entry.title, isExpanded: entry.isExtra)
            await pause(0.55)
            expect(motion.isTargetFound, "page \(page.id) bien affichée")
            motion.close()
            await pause(0.55)
        }
    }

    static func checkSettings() async {
        let motion = SettingsMotion()
        let (window, host) = await openSettings(motion)
        expect(!motion.isOpen && motion.reveal == 0, "réglages ouverts sur l'accueil")
        save(host, "accueil")
        checkMosaic()
        await checkResize(host, motion)

        for page in SettingsPage.allCases {
            if case .module(let module) = page { SettingsView.show(module) }
            motion.open(page)
            await pause(0.8)
            expect(motion.isOpen && motion.reveal == 1 && motion.page == page, "page \(page.id) ouverte")
            save(host, "page-\(page.id)")
            motion.isExpanded = true
            await pause(0.5)
            let scroll = motion.scroll
            if scroll.remaining > 1 {
                scroll.scroller.follow(-9000)
                await pause(1.1)
                expect(scroll.remaining < 1, "page \(page.id) défile jusqu'en bas")
            }
            save(host, "page-\(page.id)-bas")
            motion.close()
            await pause(0.7)
            expect(!motion.isOpen && motion.reveal == 0, "retour de \(page.id)")
        }
        await checkScroll(motion)
        await checkBack(motion)
        window.orderOut(nil)
        await checkWindow()
    }

    private static let frameKey = "NSWindow Frame \(SettingsWindowController.frameName)"

    /// La vraie fenêtre : ouverte, fermée (contenu libéré), rouverte.
    private static func checkWindow() async {
        // La taille choisie par l'utilisateur est remise telle quelle, même absente.
        let savedFrame = UserDefaults.standard.string(forKey: frameKey)
        let controller = SettingsWindowController.shared
        guard let window = controller.window else { return expect(false, "fenêtre de réglages") }
        window.alphaValue = 0
        let first = window.frame.size
        for turn in 1...2 {
            controller.showWindow()
            await pause(0.8)
            expect(window.isVisible && window.contentView?.subviews.first is NSHostingView<SettingsView>, "fenêtre ouverte \(turn)")
            expect(!controller.motion.isOpen, "fenêtre sur l'accueil \(turn)")
            if turn == 1, let frame = window.contentView?.superview { save(frame, "reglages-fenetre") }
            window.performClose(nil)
            await pause(0.3)
            expect(!window.isVisible && window.contentView == nil, "fenêtre fermée et libérée \(turn)")
        }
        await checkWindowSize(controller, window, savedSize: first)
        window.alphaValue = 1
        UserDefaults.standard.set(savedFrame, forKey: frameKey)
    }

    /// Une taille choisie est retrouvée à la réouverture ; celle de l'utilisateur est remise à la fin.
    private static func checkWindowSize(_ controller: SettingsWindowController, _ window: NSWindow, savedSize: CGSize?) async {
        let before = window.frame
        expect(before.size == savedSize ?? before.size, "taille inchangée après deux ouvertures : \(before.size)")
        controller.showWindow()
        await pause(0.4)
        expect(window.contentMinSize == SettingsScale.minimumWindow, "plus petite fenêtre : \(window.contentMinSize)")
        window.setFrame(CGRect(origin: before.origin, size: CGSize(width: 1010, height: 690)), display: true)
        window.performClose(nil)
        await pause(0.3)
        controller.showWindow()
        await pause(0.6)
        expect(window.frame.size == CGSize(width: 1010, height: 690), "taille retrouvée à la réouverture")
        let saved = UserDefaults.standard.string(forKey: frameKey)
        expect(saved?.contains("1010 690") == true, "taille enregistrée")
        window.performClose(nil)
        await pause(0.3)
        window.setFrame(before, display: false)
    }

    /// Les tuiles remplissent la grille sans se toucher ni dépasser.
    private static func checkMosaic() {
        for size in checkSizes.map(\.size) {
            let frames = MosaicGrid.tiles.map { MosaicGrid.frame($0, in: size) }
            let window = CGRect(origin: .zero, size: size)
            expect(frames.allSatisfy { window.contains($0) && $0.width > 60 && $0.height > 40 }, "tuiles dans la fenêtre")
            let overlaps = frames.enumerated().contains { index, frame in
                frames.dropFirst(index + 1).contains { $0.insetBy(dx: 1, dy: 1).intersects(frame) }
            }
            expect(!overlaps, "tuiles sans chevauchement")
            let tabs = MosaicGrid.frame(.tabBar, in: size)
            let icons = TabArrangement.current.all.map { MosaicGrid.frame(.module($0), in: size) }
            expect(icons.allSatisfy(tabs.contains) && zip(icons, icons.dropFirst()).allSatisfy { $0.maxX + 6 < $1.minX }, "icônes rangées dans la tuile Onglets")
        }
    }

    private static func event(dx: Int32, dy: Int32) -> NSEvent? {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0)
            .flatMap(NSEvent.init(cgEvent:))
    }

    /// Défilement amorti : progressif, sans jamais dépasser ni revenir.
    private static func checkScroll(_ motion: SettingsMotion) async {
        motion.open(.gestures, isExpanded: true)
        await pause(0.9)
        let scroll = motion.scroll
        expect(scroll.scroller.scrollView != nil, "défilement vertical trouvé")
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
        let monitor = SettingsWheelMonitor.Coordinator()
        let isTaken = event(dx: 0, dy: -30).map { monitor.handle($0, motion: motion) == nil }
        expect(isTaken == (Defaults[.settingsSoftness] == .damped), "geste vertical bien aiguillé")
        motion.close()
        await pause(0.7)
        let onHome = event(dx: 0, dy: -30).map { monitor.handle($0, motion: motion) == nil }
        expect(onHome == false, "accueil : rien à faire défiler")
    }

    /// Deux doigts vers la droite : un petit geste revient en place, un grand referme.
    private static func checkBack(_ motion: SettingsMotion) async {
        motion.open(.closed)
        await pause(0.8)
        motion.drag(by: 60)
        expect(motion.reveal < 1 && motion.reveal > 0.7, "la page suit les doigts")
        motion.endDrag()
        await pause(0.7)
        expect(motion.isOpen && motion.reveal == 1, "petit geste : la page reste")
        motion.drag(by: 200)
        motion.endDrag()
        await pause(0.7)
        expect(!motion.isOpen && motion.reveal == 0, "grand geste : retour à l'accueil")
        // Ouvrir et refermer dans la foulée ne laisse pas une page à moitié ouverte.
        motion.open(.general)
        motion.close()
        await pause(0.8)
        expect(!motion.isOpen && motion.reveal == 0, "ouverture annulée aussitôt")
    }

    private static func checkSearch() {
        func first(_ query: String) -> String? { SettingsEntry.all.first { $0.matches(query) }?.key }
        expect(first("batt") != nil && first("zzz") == nil, "recherche simple")
        expect(first("ECRAN") != nil && first("ecran moniteur") != nil, "recherche sans accents ni majuscules")
        expect(Set(SettingsEntry.all.map(\.id)).count == SettingsEntry.all.count, "réglages cherchés sans doublon")
        expect(SettingsEntry.suggestions.count == 5, "suggestions trouvées")
    }

    /// Chaque réglage de la recherche existe dans sa page, et on y arrive.
    private static func checkTargets(_ motion: SettingsMotion) async {
        // Les mises à jour demandent Sparkle, absent de ce contrôle.
        for entry in SettingsEntry.all where entry.key != "Software updates" {
            motion.open(entry.page, row: entry.title, isExpanded: entry.isExtra)
            for _ in 0..<20 where !motion.isTargetFound { await pause(0.05) }
            expect(motion.isTargetFound, "recherche : \(entry.page.id) › \(entry.key)")
        }
        motion.open(.general, row: "Quit MyNotch", isExpanded: true)
        await pause(1.6)
        let expected = motion.scroll.offset
        expect(motion.scroll.offset > 100, "la page va à la ligne cherchée")
        // Une recherche lancée depuis une autre ligne, encore éclairée, arrive au même endroit.
        for entry in SettingsEntry.all.filter({ $0.key != "Software updates" && $0.key != "Quit MyNotch" }).suffix(5) {
            motion.open(entry.page, row: entry.title, isExpanded: entry.isExtra)
            await pause(0.5)
            motion.open(.general, row: "Quit MyNotch", isExpanded: true)
            await pause(1.7)
            expect(abs(motion.scroll.offset - expected) < 2, "même arrivée depuis \(entry.page.id)")
        }
        await pause(2.6)
        expect(motion.target == nil, "la ligne cherchée s'éteint")
        motion.close()
        await pause(0.7)
    }

    /// Changer la taille ou les onglets de l'encoche déplace aussi tout ce qui est sous l'aperçu.
    private static func checkResize(_ host: NSView, _ motion: SettingsMotion) async {
        let panel = Defaults[.panelSize], bar = Defaults[.tabBarStyle]
        for (index, choice) in [(PanelSize.large, TabBarStyle.bottom), (.compact, .icons)].enumerated() {
            Defaults[.panelSize] = choice.0
            Defaults[.tabBarStyle] = choice.1
            await pause(0.6)
            save(host, "taille-\(index)-accueil")
            motion.open(.style)
            await pause(0.8)
            save(host, "taille-\(index)-page")
            motion.close()
            await pause(0.6)
        }
        Defaults[.panelSize] = panel
        Defaults[.tabBarStyle] = bar
        await pause(0.6)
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
