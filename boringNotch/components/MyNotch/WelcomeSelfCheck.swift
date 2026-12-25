//
//  WelcomeSelfCheck.swift
//  MyNotch
//
//  Contrôle de la première ouverture (Debug seulement). Aucun accès n'est demandé.
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkWelcome() async {
        let saved = BoringViewCoordinator.shared.firstLaunch
        defer { BoringViewCoordinator.shared.firstLaunch = saved }
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        let window = BoringNotchSkyLightWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.contentView = host
        window.orderFrontRegardless()
        await pause(0.5)
        expect(!window.canBecomeKey, "pas de clavier hors accueil")

        let welcome = Welcome.shared, source = Defaults[.mediaController]
        BoringViewCoordinator.shared.firstLaunch = true
        welcome.start(in: vm)
        let start = Date()
        expect(window.canBecomeKey, "clavier disponible pendant l'accueil")
        for time in [1.2, 2.4, 4.4] {
            await pause(time - Date().timeIntervalSince(start))
            save(host, "accueil-bonjour-\(time)")
        }
        while welcome.step == .hello, Date().timeIntervalSince(start) < 8 { await pause(0.05) }
        let elapsed = Date().timeIntervalSince(start)
        expect(welcome.step == .music && (4.8...6.2).contains(elapsed), "bonjour puis musique (\(elapsed) s)")

        vm.close()
        vm.open()
        expect(vm.isShowingWelcome && vm.notchState == .open, "rien ne ferme l'accueil par accident")

        for step in welcome.countedSteps {
            expect(welcome.step == step, "étape \(step)")
            await pause(0.7)
            save(host, "accueil-\(step)")
            let page = NSHostingView(
                rootView: WelcomePage(step: step, access: WelcomeAccess()).frame(width: step.size.width)
                    .fixedSize(horizontal: false, vertical: true))
            let needed = page.fittingSize.height
            print("hauteur", step, needed, "sur", step.size.height)
            expect(needed <= step.size.height, "la page \(step) tient dans l'encoche")
            if step == .gestures {
                for index in 0..<4 {
                    await pause(0.55)
                    save(host, "accueil-gestes-\(index)")
                }
            }
            if step == .city {
                expect(window.isKeyWindow, "l'encoche a le clavier")
                (window.firstResponder as? NSTextView)?.insertText("Lyon", replacementRange: NSRange())
                await pause(2.5)
                save(host, "accueil-city-lyon")
                welcome.back()
                expect(welcome.step == .music, "retour")
                welcome.next()
            }
            welcome.next()
        }
        expect(!welcome.isRunning && vm.notchState == .closed, "l'accueil referme l'encoche")
        expect(!window.isKeyWindow, "le clavier est rendu")
        expect(!BoringViewCoordinator.shared.firstLaunch, "l'accueil ne revient pas")
        expect(Defaults[.mediaController] == source, "source musicale inchangée")
        await pause(0.8)
        save(host, "accueil-fini")
        vm.open(on: .music)
        expect(vm.notchState == .open, "l'encoche s'ouvre normalement ensuite")

        welcome.start(in: vm, steps: [.music])
        expect(welcome.countedSteps == [.music] && !welcome.canGoBack, "choix de la source seul")
        welcome.finish()
        window.orderOut(nil)
    }
}
#endif
