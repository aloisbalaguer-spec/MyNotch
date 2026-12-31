//
//  SnapSelfCheck.swift
//  MyNotch
//
//  Contrôle des zones de fenêtres, du rangement des onglets et de l'annulation (Debug seulement).
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    /// Sans affichage : géométrie, ordre des onglets, reconnaissance d'un déplacement.
    static func checkSnapRules() {
        let area = CGRect(x: 0, y: 38, width: 1512, height: 900)
        for layout in SnapLayout.allCases {
            let zones = layout.zones.indices.map { layout.frame(of: $0, in: area, gap: 5) }
            expect(zones.allSatisfy { area.insetBy(dx: 4.9, dy: 4.9).contains($0) }, "\(layout.rawValue) : 5 pt avec les bords")
            let isApart = zones.enumerated().allSatisfy { index, zone in
                zones.dropFirst(index + 1).allSatisfy { !$0.insetBy(dx: -4.9, dy: -4.9).insetBy(dx: 0.1, dy: 0.1).intersects(zone) }
            }
            expect(isApart, "\(layout.rawValue) : 5 pt entre les fenêtres")
        }
        for size in PanelSize.allCases {
            let palette = SnapPalette(width: size.width, headerHeight: 38, scale: size.scale)
            let frames = SnapLayout.allCases.indices.map(palette.frame)
            expect(frames.allSatisfy { $0.minX >= 17 && $0.maxX <= size.width - 17 && $0.maxY <= 38 + 192 * size.scale }, "palette dans l'encoche \(size.rawValue)")
            let isExact = SnapLayout.allCases.enumerated().allSatisfy { index, layout in
                layout.zones.indices.allSatisfy { zone in
                    let frame = layout.frame(of: zone, in: palette.frame(index), gap: SnapPalette.zoneGap)
                    return palette.target(at: CGPoint(x: frame.midX, y: frame.midY)) == SnapTarget(layout: layout, zone: zone)
                }
            }
            expect(isExact, "chaque zone se vise \(size.rawValue)")
            expect(palette.target(at: CGPoint(x: size.width / 2, y: 10)) == nil, "l'en-tête ne vise rien \(size.rawValue)")
        }

        let start = CGRect(x: 100, y: 200, width: 800, height: 500)
        let drag = SnapDrag(window: SnapWindow(id: 1, pid: 1, app: "Essai", bounds: start))
        expect(drag.isMoving(to: start.offsetBy(dx: 40, dy: -150)), "fenêtre déplacée reconnue")
        expect(!drag.isMoving(to: start), "fenêtre immobile : rien")
        expect(!drag.isMoving(to: CGRect(x: 100, y: 60, width: 800, height: 640)), "redimensionnée par le haut : rien")
        expect(drag.isMoving(to: CGRect(x: 300, y: 60, width: 600, height: 400)), "fenêtre déjà rangée puis attrapée")
        let edge = SnapCenter.origin(of: CGSize(width: 700, height: 440), wanted: CGRect(x: 1010, y: 43, width: 497, height: 440), in: area)
        expect(edge == CGPoint(x: 812, y: 43), "une fenêtre trop large reste à l'écran")

        let tabs = TabArrangement(shown: [.music, .calendar, .weather], hidden: [.mac])
        expect(tabs.moving(.weather, to: 0).shown == [.weather, .music, .calendar], "onglet déplacé")
        expect(tabs.moving(.mac, to: 0) == tabs, "onglet caché : pas déplacé")
        expect(tabs.toggling(.calendar).all == [.music, .weather, .calendar, .mac], "onglet caché rangé à la fin")
        expect(tabs.toggling(.mac).shown.last == .mac, "onglet remis")
        let single = TabArrangement(shown: [.music], hidden: [.mac])
        expect(single.toggling(.music) == single, "le dernier onglet reste")

        let undo = RemovalUndo()
        var restored = 0
        undo.offer { restored += 1 }
        undo.undo()
        undo.undo()
        expect(restored == 1 && !undo.isOffered, "annulé une seule fois")
    }

    static func checkSnap() async {
        await checkBattery()
        checkClipboardUndo()
        await photographBar()
        await photographSnap()
        await checkRealWindow()
    }

    /// Le niveau tient dans l'encoche fermée ; une photo montre tous les états.
    private static func checkBattery() async {
        let widest = NSHostingView(rootView: BatteryGlyph(
            level: 100, isCharging: true, isLowPower: false, height: ClosedNotchLayout.batteryHeight)).fittingSize.width
        expect(widest <= ClosedNotchLayout.batteryWidth, "la batterie en charge tient dans l'encoche fermée (\(widest))")
        let window = NSWindow(contentRect: CGRect(x: -4000, y: -4000, width: 220, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: VStack(alignment: .trailing, spacing: 14) {
            ForEach([9, 38, 52, 100], id: \.self) { level in
                HStack(spacing: 24) {
                    BatteryGlyph(level: level, isCharging: false, isLowPower: false)
                    BatteryGlyph(level: level, isCharging: true, isLowPower: false)
                }
            }
            BatteryGlyph(level: 45, isCharging: false, isLowPower: true)
            BatteryGlyph(level: 45, isCharging: false, isLowPower: false, showsLevel: false)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.black))
        window.orderFrontRegardless()
        await pause(0.5)
        photo([window], "batterie")
        window.orderOut(nil)
    }

    private static func checkClipboardUndo() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let store = ClipboardStore(board: board)
        for text in ["Un", "Deux", "Trois"] {
            board.clearContents()
            board.setString(text, forType: .string)
            store.check()
        }
        store.remove(store.items[1])
        expect(store.items.map(\.text) == ["Trois", "Un"] && store.undo.isOffered, "copie supprimée")
        store.undo.undo()
        expect(store.items.map(\.text) == ["Trois", "Deux", "Un"], "copie remise à sa place")
        store.remove(store.items[0])
        store.clear()
        store.undo.undo()
        expect(store.items.isEmpty, "tout effacer ne s'annule pas")
    }

    private static func stage() -> (NSWindow, NSWindow, BoringViewModel) {
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        let frame = CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize)
        let back = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        back.contentView = NSHostingView(rootView: LinearGradient(colors: [.orange, .indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
        let window = BoringNotchSkyLightWindow(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        back.orderFrontRegardless()
        window.orderFrontRegardless()
        return (back, window, vm)
    }

    private static func photographBar() async {
        let (back, window, vm) = stage()
        vm.open(on: .calendar)
        await pause(1)
        photo([back, window], "barre-repos")
        vm.close()
        await pause(0.6)
        GlassTabBar.isOpenForCheck = true
        vm.open(on: .calendar)
        await pause(1)
        photo([back, window], "barre-ouverte")
        vm.close()
        GlassTabBar.isOpenForCheck = false
        await pause(0.6)
        window.orderOut(nil)
        back.orderOut(nil)
    }

    private static func photographSnap() async {
        guard let screen = NSScreen.main else { return }
        let (back, window, vm) = stage(), center = SnapCenter.shared
        await pause(0.8)
        center.show(.choose(SnapTarget(layout: .oneTwo, zone: 1)), on: screen, host: vm)
        await pause(1)
        expect(vm.notchState == .open && vm.isHeldOpen, "zones : l'encoche s'ouvre et reste ouverte")
        photo([back, window], "zones")
        let me = SnapWindow(id: 1, pid: ProcessInfo.processInfo.processIdentifier, app: "MyNotch", bounds: .zero)
        let others = (0..<4).map { SnapWindow(id: CGWindowID($0 + 2), pid: me.pid, app: "MyNotch", bounds: .zero, title: ["Notes de cours", "Rapport final", "Photos", "Plan"][$0]) }
        center.show(.fill(.oneTwo, zone: 1, windows: others), on: screen, host: vm)
        await pause(0.8)
        photo([back, window], "zones-suite")
        center.show(.explain, on: screen, host: vm)
        await pause(0.6)
        photo([back, window], "zones-accord")
        vm.close()
        await pause(0.8)
        expect(center.step == nil && !vm.isHeldOpen && vm.notchState == .closed, "encoche fermée : zones terminées")
        window.orderOut(nil)
        back.orderOut(nil)
    }

    /// Déplace vraiment une fenêtre d'essai par l'assistant, si macOS l'autorise sur ce Mac.
    private static func checkRealWindow() async {
        let windows = SnapWindows.visible()
        expect(windows.allSatisfy { $0.pid != ProcessInfo.processInfo.processIdentifier && !$0.bounds.isEmpty }, "fenêtres à l'écran lisibles (\(windows.count))")
        guard await XPCHelperClient.shared.isAccessibilityAuthorized(), let screen = NSScreen.main else {
            return print("NON VERIFIE déplacement réel : pas d'autorisation d'Accessibilité")
        }
        let window = NSWindow(
            contentRect: CGRect(x: screen.visibleFrame.midX - 200, y: screen.visibleFrame.midY - 150, width: 400, height: 300),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Essai MyNotch"
        window.minSize = CGSize(width: 300, height: 200)
        window.orderFrontRegardless()
        await pause(0.5)
        let pid = ProcessInfo.processInfo.processIdentifier, id = CGWindowID(window.windowNumber)
        for target in [SnapTarget(layout: .halves, zone: 1), SnapTarget(layout: .quarters, zone: 2), SnapTarget(layout: .full, zone: 0)] {
            let wanted = SnapCenter.frame(target, on: screen)
            let result = await XPCHelperClient.shared.placeWindow(id, of: pid, in: wanted, raises: false)
            await pause(0.3)
            let now = SnapWindows.flipped(window.frame)
            print("place", target, "voulu", wanted, "obtenu", result ?? .null, "réel", now)
            expect(abs(now.minX - wanted.minX) < 2 && abs(now.minY - wanted.minY) < 2 && abs(now.width - wanted.width) < 2 && abs(now.height - wanted.height) < 2,
                "fenêtre placée \(target.layout.rawValue)")
        }
        let title = await XPCHelperClient.shared.windowTitle(id, of: pid)
        expect(title == "Essai MyNotch", "titre lu")
        window.orderOut(nil)
    }
}
#endif
