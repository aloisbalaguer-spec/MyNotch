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
        sampleEvents()
        await pause(1)

        let isGlass = OpenNotchGlass.isSupported && Defaults[.openNotchGlass]
        let notices = NoticeCenter.shared
        let height = vm.closedNotchSize.height
        func brightness(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            guard let image = snapshot([back, window]) else { return -1 }
            let bitmap = NSBitmapImageRep(cgImage: image)
            let scale = CGFloat(bitmap.pixelsWide) / frame.width
            return bitmap.colorAt(x: Int((frame.midX - frame.minX + x) * scale), y: Int(y * scale))?
                .usingColorSpace(.sRGB)?.brightnessComponent ?? -1
        }
        func show(_ name: String, _ content: NotchNotice.Content) async {
            while notices.current != nil { notices.dismiss() }
            await pause(0.5)
            notices.announce(NotchNotice(subject: name, content: content, priority: .timer, duration: 20))
            for step in 1...3 { await pause(0.06); photo([back, window], "goutte-\(name)-arrive\(step)") }
            for _ in 0..<4 { sampleMusic(); await pause(0.2) }
            photo([back, window], "goutte-\(name)")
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
        await show("minuteur", .timerEnd(.timer(minutes: 25)))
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
        await click(window, at: button)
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
    private static func click(_ window: NSWindow, at point: CGPoint) async {
        let place = CGPoint(x: window.frame.width / 2 + point.x, y: window.frame.height - point.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
                with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            if let event { window.sendEvent(event) }
            await pause(0.08)
        }
        await pause(0.8)
    }
}
#endif
