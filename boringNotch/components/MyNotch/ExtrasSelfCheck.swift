//
//  ExtrasSelfCheck.swift
//  MyNotch
//
//  Contrôle du verre, des notes, du presse-papiers, de l'état du Mac et des profils selon l'heure (Debug seulement).
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkNewRules() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute)) ?? .now
        }
        let hours = [ProfileHour(profileID: "a", minute: 480), ProfileHour(profileID: "b", minute: 1140)]
        func slot(_ date: Date) -> (ProfileHour, String)? { ProfileSchedule.current(hours, at: date, calendar: calendar) }
        expect(slot(at(10, 8))?.0.profileID == "a" && slot(at(10, 7, 59))?.0.profileID == "b", "horaire : change à l'heure pile")
        expect(slot(at(10, 23))?.1 == slot(at(11, 3))?.1, "horaire : la nuit prolonge la soirée")
        expect(slot(at(10, 9))?.1 != slot(at(11, 9))?.1, "horaire : repris chaque jour")
        expect(slot(at(28, 23))?.1 == slot(at(29, 4))?.1, "horaire : tient au changement d'heure")
        expect(ProfileSchedule.current([], at: .now, calendar: calendar) == nil, "horaire vide : rien")
        expect(ProfileSchedule.freeMinute(hours) == 90, "horaire : nouvelle heure dans la plus longue plage")
        expect(
            ProfileHorizon.minute(at: 0.9, for: hours[0], among: hours) == 1125
                && ProfileHorizon.minute(at: -1, for: hours[0], among: hours) == 0
                && ProfileHorizon.minute(at: 2, for: hours[1], among: hours) == 1425, "horaire : un point ne dépasse pas l'autre")

        let kinds: [(String, ClipItem.Kind)] = [
            ("Bonjour, à demain", .text), ("https://www.apple.com/fr", .link), ("#8DB8FF", .color(0x8DB8FF)),
            ("let a = [1, 2]\nprint(a)", .code), ("06 12 34 56 78", .phone), ("Le code est {ici} non", .code),
            ("Voir https://apple.com demain", .text),
        ]
        for (text, kind) in kinds { expect(ClipReader.kind(of: text) == kind, "copie reconnue : \(text.prefix(18))") }

        for count in 7...NotchViews.allCases.count {
            let room = (PanelSize.regular.width - 200) / 2 - 20
            let width = TabSelectionView.cellWidth(count: count, room: room)
            expect((width + 2) * CGFloat(count) + 4 <= room + 1 && width >= 15, "\(count) onglets à gauche de l'encoche")
        }
        for size in PanelSize.allCases where GlassTabBar.width(count: NotchViews.allCases.count) > size.width {
            expect(false, "barre du bas trop large \(size.rawValue)")
        }
        expect(MacFormat.rate(2_400_000).number.count == 3 && MacFormat.rate(24_000_000).number == "24", "débit lisible")
    }

    static func checkExtras() async {
        await checkGlass()
        await checkClipboard()
        await checkMac()
        await checkNotes()
        await photographHorizon()
    }

    /// Des rayures doivent se voir à travers la barre, dans la vraie fenêtre de l'encoche.
    private static func checkGlass() async {
        let frame = CGRect(x: -4000, y: -4000, width: 400, height: 90)
        let back = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(
            rootView: HStack(spacing: 0) { ForEach(0..<20) { ($0 % 2 == 0 ? Color.white : .black).frame(width: 20) } })
        let window = BoringNotchSkyLightWindow(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: NotchGlass(shape: Capsule()).frame(width: 340, height: 48).padding(20))
        back.orderFrontRegardless()
        window.orderFrontRegardless()
        await pause(0.8)
        expect(!window.isKeyWindow, "la barre reste sans clavier")
        guard let image = snapshot([back, window]), Defaults[.glassClarity] == 1 else { return expect(false, "photo du verre") }
        photo([back, window], "verre")
        let bitmap = NSBitmapImageRep(cgImage: image)
        let row = stride(from: bitmap.pixelsWide / 4, to: bitmap.pixelsWide * 3 / 4, by: 2)
            .compactMap { bitmap.colorAt(x: $0, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)?.brightnessComponent }
        let contrast = (row.max() ?? 0) - (row.min() ?? 0)
        expect(contrast > 0.25, "on voit à travers la barre (contraste \(contrast))")
        window.orderOut(nil)
        back.orderOut(nil)
    }

    /// L'encoche ouverte : noire en haut, et le fond d'écran visible en bas seulement si le verre est activé.
    static func checkOpenGlass() async {
        expect(GlassMelt.amount(at: 0.5) == 0 && GlassMelt.amount(at: 1) == 1, "noir jusqu'à mi-hauteur, verre en bas")
        let frame = CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize)
        let back = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: CheckWallpaper())
        let window = BoringNotchSkyLightWindow(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        back.hasShadow = false
        window.hasShadow = false
        back.orderFrontRegardless()
        window.orderFrontRegardless()
        await pause(1)
        let isGlass = OpenNotchGlass.isSupported && Defaults[.openNotchGlass]
        vm.open(on: .music)
        for step in 1...4 {
            await pause(0.05)
            photo([back, window], "verre-ouverture\(step)")
        }
        for module in NotchViews.enabled {
            vm.open(on: module)
            for _ in 0..<8 { sampleMusic(); sampleEvents(); await pause(0.2) }
            photo([back, window], "verre-\(module)")
            guard let image = snapshot([back, window]) else { expect(false, "photo \(module)"); continue }
            let bitmap = NSBitmapImageRep(cgImage: image)
            let scale = CGFloat(bitmap.pixelsWide) / frame.width
            func brightness(at y: CGFloat) -> CGFloat {
                // Contre le bord gauche : aucun panneau n'y dessine rien.
                let x = (frame.width - vm.notchSize.width) / 2 + cornerRadiusInsets.opened.top + 5
                return bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB)?.brightnessComponent ?? -1
            }
            let hasDecor = module == .music || module == .weather
            if isGlass || !hasDecor { expect(brightness(at: vm.notchSize.height * 0.3) < 0.03, "\(module) : noir en haut") }
            let bottom = brightness(at: vm.notchSize.height * 0.86)
            if isGlass { expect(bottom > 0.12, "\(module) : verre en bas (\(bottom))") }
            else if !hasDecor { expect(bottom < 0.03, "\(module) : noir en bas (\(bottom))") }
        }
        vm.close()
        for step in 1...4 {
            await pause(0.04)
            photo([back, window], "verre-fermeture\(step)")
        }
        await pause(0.8)
        photo([back, window], "verre-ferme")
        window.orderOut(nil)
        back.orderOut(nil)
    }

    /// Un presse-papiers privé : celui de l'utilisateur n'est ni lu ni modifié.
    private static func checkClipboard() async {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let store = ClipboardStore(board: board)
        func put(_ text: String, extra: String? = nil) {
            board.clearContents()
            board.setString(text, forType: .string)
            if let extra { board.setString("", forType: .init(extra)) }
            store.check()
        }
        put("Premier")
        put("Deuxième")
        put("Premier")
        expect(store.items.map(\.text) == ["Premier", "Deuxième"], "copies gardées, sans doublon")
        put("secret", extra: "org.nspasteboard.ConcealedType")
        board.clearContents()
        board.writeObjects([URL(fileURLWithPath: "/tmp/essai.txt") as NSURL])
        store.check()
        expect(store.items.count == 2, "mot de passe et fichier ignorés")
        store.copy(store.items[1])
        store.check()
        expect(board.string(forType: .string) == "Deuxième" && store.items.count == 2 && store.copied != nil, "recopié sans se relire")
        for index in 0..<30 { put("Copie \(index)") }
        expect(store.items.count == ClipboardStore.maximum && store.items.first?.text == "Copie 29", "20 copies au plus")
        let picture = NSImage(size: CGSize(width: 900, height: 600), flipped: false) { rect in
            NSGradient(starting: .systemOrange, ending: .systemPurple)?.draw(in: rect, angle: -60)
            return true
        }
        board.clearContents()
        board.setData(picture.tiffRepresentation ?? Data(), forType: .tiff)
        store.check()
        expect(store.items.first?.kind == .image && store.items.first?.preview != nil, "image copiée")
        store.check(at: Date().addingTimeInterval(86_400))
        expect(store.items.isEmpty, "copies effacées le lendemain")
    }

    private static func checkMac() async {
        let monitor = MacMonitor.shared
        expect(!monitor.isMeasuring, "rien n'est mesuré au départ")
        expect(MacCounters.network() != nil, "réseau lisible dans le bac à sable")
        monitor.watch("essai", every: 0.2)
        await pause(1.2)
        let sample = monitor.current
        print("mac", sample.map { "\($0)" } ?? "aucune mesure")
        expect(sample.map { (0...1).contains($0.processor) && $0.memory > 0.1 && $0.memory < 1 } == true, "mesures plausibles")
        monitor.leave("essai")
        expect(!monitor.isMeasuring, "mesure arrêtée quand personne ne regarde")
    }

    /// Le clavier va aux notes pendant la saisie, puis repart. Rien n'est ajouté aux vraies notes.
    private static func checkNotes() async {
        let store = NotesStore.shared, before = store.tasks
        expect(!store.add("   ") && store.tasks == before, "tâche vide refusée")
        store.add(" Essai ")
        let task = store.tasks.last
        expect(task?.text == "Essai" && store.remaining == before.count { !$0.isDone } + 1, "tâche ajoutée")
        task.map(store.toggle)
        expect(store.tasks.last?.isDone == true, "tâche cochée")
        store.tasks.last.map(store.remove)
        expect(store.tasks == before && store.undo.isOffered, "tâche retirée")
        store.undo.undo()
        expect(store.tasks.count == before.count + 1 && store.tasks.last?.text == "Essai", "tâche remise")
        store.tasks.last.map(store.remove)
        store.undo.forget()
        expect(store.tasks == before, "tâche retirée pour de bon")

        guard Defaults[.showNotes] else { return }
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        let window = BoringNotchSkyLightWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.contentView = host
        window.orderFrontRegardless()
        store.add("Essai")
        await pause(2.6)
        photo([window], "ferme-notes-mac")
        store.tasks.last.map(store.remove)
        if Defaults[.showMac] {
            vm.open(on: .mac)
            await pause(9)
            photo([window], "courbe")
            vm.close()
            await pause(0.6)
        }
        vm.open(on: .notes)
        await pause(0.8)
        expect(window.canBecomeKey && !window.isKeyWindow, "notes : clavier disponible, pas encore pris")
        guard let editor = textView(in: host) else { return expect(false, "champ de note trouvé") }
        expect(editor.needsPanelToBecomeKey, "un clic dans la note prend le clavier")
        window.makeKey()
        window.makeFirstResponder(editor)
        await pause(0.4)
        expect(vm.isHeldOpen, "l'encoche reste ouverte pendant la saisie")
        BoringViewCoordinator.shared.currentView = .calendar
        await pause(0.7)
        expect(!vm.isHeldOpen && !window.isKeyWindow && !window.canBecomeKey, "autre onglet : clavier rendu")
        BoringViewCoordinator.shared.currentView = .notes
        await pause(0.7)
        window.makeKey()
        window.makeFirstResponder(editor)
        await pause(0.4)
        vm.close()
        await pause(0.7)
        expect(!vm.isHeldOpen && !window.isKeyWindow && NotchKeyboard.notePanes == 0, "encoche fermée : clavier rendu")
        window.orderOut(nil)
    }

    private static func textView(in view: NSView) -> NSTextView? {
        (view as? NSTextView) ?? view.subviews.lazy.compactMap(textView).first
    }

    private static func photographHorizon() async {
        let hours = [
            ProfileHour(profileID: "class", minute: 480), ProfileHour(profileID: "everyday", minute: 1080),
            ProfileHour(profileID: "evening", minute: 1290),
        ]
        let view = VStack(spacing: 12) {
            ForEach([420, 780, 1155, 1380], id: \.self) {
                ProfileHorizon(hours: hours, profiles: NotchProfiles.initial, fixedMinute: $0)
            }
            HStack {
                ForEach(ClipboardStore.samples(at: Date())) { ClipCard(item: $0, scale: 0.8) }
            }
        }
        .frame(width: 644).padding(16).background(SettingsStyle.card).environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: host.fittingSize), styleMask: .borderless,
            backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        await pause(0.6)
        photo([window], "horizon")
        window.orderOut(nil)
    }

    /// Le profil change à l'heure dite, un choix à la main tient, la concentration passe avant.
    static func checkSchedule() {
        let store = UserDefaults.standard
        let before = store.persistentDomain(forName: bundleIdentifier) ?? [:]
        defer { store.setPersistentDomain(before, forName: bundleIdentifier) }
        Defaults.reset(.notchProfiles, .activeProfileID, .profileBeforeFocus, .lastProfileHour)
        Defaults[.profileHours] = [
            ProfileHour(profileID: "class", minute: 480), ProfileHour(profileID: "evening", minute: 1140),
            ProfileHour(profileID: "supprimé", minute: 1200),
        ]
        Defaults[.profileScheduleOn] = true
        let schedule = ProfileSchedule.shared, today = Calendar.current.startOfDay(for: Date())
        func check(_ hour: Double) { schedule.check(at: today.addingTimeInterval(hour * 3600)) }
        check(9)
        expect(Defaults[.activeProfileID] == "class", "8 h passées : profil Cours")
        NotchProfiles.activate("everyday")
        check(12)
        expect(Defaults[.activeProfileID] == "everyday", "choix à la main gardé")
        check(20.5)
        expect(Defaults[.activeProfileID] == "evening", "19 h passées : profil Soirée, profil supprimé ignoré")
        NotchProfiles.focusChanged(to: "everyday")
        check(33)
        expect(Defaults[.activeProfileID] == "everyday", "concentration prioritaire")
        NotchProfiles.focusChanged(to: nil)
        expect(Defaults[.activeProfileID] == "class", "fin de concentration : profil de l'heure")
        let first = ProfileSchedule.valid(Defaults[.profileHours])[0]
        schedule.update(first, minute: 1140)
        expect(ProfileSchedule.valid(Defaults[.profileHours])[0].minute == 480, "heure déjà prise refusée")
        Defaults[.profileScheduleOn] = false
        check(44)
        expect(Defaults[.activeProfileID] == "class" || Defaults[.activeProfileID] == "evening", "horaire coupé")
    }
}
#endif
