//
//  SettingsFluidityCheck.swift
//  MyNotch
//
//  Mesure la fluidité des réglages (Debug seulement) :
//  `--notch-check --part fluidity`, à lancer seul.
//

#if DEBUG
import AppKit
import SwiftUI

/// Temps passé par le fil principal à préparer chaque image.
@MainActor
private final class FrameMeter {
    private var observer: CFRunLoopObserver?
    private var wake: CFTimeInterval?
    private var work: UInt64 = 0
    /// Temps de calcul seul : le reste d'une image longue est de l'attente (écran, carte graphique).
    private static var cpu: UInt64 { clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) }
    private(set) var busy: [Double] = []
    private(set) var late: [String] = []
    private var origin: CFTimeInterval = 0

    func start() {
        busy = []
        late = []
        origin = CACurrentMediaTime()
        let activities = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
            | CFRunLoopActivity.beforeTimers.rawValue
        // Après tous les autres observateurs : le rendu de SwiftUI et de Core Animation est compté.
        observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, CFIndex.max) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                if activity == .afterWaiting {
                    self.wake = CACurrentMediaTime()
                    self.work = Self.cpu
                } else if let wake = self.wake {
                    // Images enchaînées sans pause : chaque tour de boucle compte à part.
                    defer {
                        self.wake = activity == .beforeTimers ? CACurrentMediaTime() : nil
                        self.work = Self.cpu
                    }
                    let duration = (CACurrentMediaTime() - wake) * 1000
                    self.busy.append(duration)
                    if duration > 1000.0 / 60 {
                        self.late.append(String(
                            format: "%.1f ms dont %.1f de calcul, à %.2f s", duration,
                            Double(Self.cpu - self.work) / 1_000_000, wake - self.origin))
                    }
                }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func stop() {
        if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        observer = nil
    }
}

extension NotchSelfCheck {
    /// Une image toutes les 16,7 ms à 60 Hz ; au-delà, l'œil voit une saccade.
    private static let frameBudget = 1000.0 / 60

    /// L'encoche elle-même : ouverture, changement d'onglet et fermeture, à lancer seul (`--part opening`).
    static func checkOpening() async {
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        let window = BoringNotchSkyLightWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.orderFrontRegardless()
        await pause(2)
        for turn in 1...4 {
            await measure("ouvrir l'encoche \(turn)") { vm.open(on: .music); await pause(0.8) }
            for module in [NotchViews.weather, .calendar] {
                await measure("vers \(module) \(turn)") {
                    BoringViewCoordinator.shared.currentView = module
                    await pause(0.8)
                }
            }
            await measure("fermer l'encoche \(turn)") { vm.close(); await pause(0.8) }
        }
        // La goutte d'eau : arrivée et départ d'une commande du clavier.
        for turn in 1...4 {
            await measure("goutte arrive \(turn)") {
                BoringViewCoordinator.shared.sneakPeek = .init(show: true, type: .volume, value: 0.5)
                await pause(0.5)
            }
            await measure("goutte repart \(turn)") {
                BoringViewCoordinator.shared.sneakPeek.show = false
                await pause(0.5)
            }
        }
        // Encoche ouverte : la barre devient l'annonce, puis redevient la barre.
        vm.open(on: .weather)
        await pause(1)
        for turn in 1...3 {
            await measure("barre vers annonce \(turn)") {
                NoticeCenter.shared.line("essai", icon: "cloud.rain.fill", title: "Pluie", detail: .text("dans 12 min"))
                await pause(0.7)
            }
            await measure("annonce vers barre \(turn)") { NoticeCenter.shared.dismiss(); await pause(0.6) }
        }
        vm.close()
        window.orderOut(nil)
    }

    static func checkFluidity() async {
        let motion = SettingsMotion()
        let window = NSWindow(
            contentRect: CGRect(origin: NSScreen.main?.visibleFrame.origin ?? .zero, size: CGSize(width: 900, height: 720)),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        let host = NSHostingView(rootView: SettingsView(motion: motion))
        window.contentView = host
        window.orderFrontRegardless()
        await pause(1.2)
        sampleMusic()
        sampleEvents()
        await pause(1.5)

        await measure("repos") { await pause(1) }
        // Deux tours : le premier paie les mises en place, le second doit être parfait.
        for turn in 1...2 {
            for page in [SettingsPage.style, .module(.music), .module(.weather), .closed, .alerts, .general] {
                await measure("ouvrir \(page.id) \(turn)") { motion.open(page); await pause(0.7) }
                await measure("refermer \(page.id) \(turn)") { motion.close(); await pause(0.7) }
            }
            await measure("deux doigts \(turn)") {
                motion.open(.closed)
                await pause(0.7)
                for _ in 0..<60 { motion.drag(by: 2); await pause(1.0 / 60) }
                motion.endDrag()
                await pause(0.7)
            }
            motion.open(.gestures)
            await pause(0.8)
            await measure("plus d'options \(turn)") {
                withAnimation(.easeInOut(duration: 0.42)) { motion.isExpanded = true }
                await pause(0.7)
            }
            await measure("défilement \(turn)") {
                for direction in [-40.0, 40] {
                    for _ in 0..<30 { motion.scroll.scroller.follow(direction); await pause(1.0 / 60) }
                    await pause(0.5)
                }
            }
            motion.close()
            await pause(0.7)
        }
        await measure("redimensionner l'accueil") { await resize(window) }
        motion.open(.module(.music))
        await pause(0.8)
        await measure("redimensionner une page") { await resize(window) }
        motion.close()
        await pause(0.7)
        await checkReveal(motion, host)
        window.orderOut(nil)
    }

    /// Comme en tirant le coin de la fenêtre : jusqu'en grand, puis retour.
    private static func resize(_ window: NSWindow) async {
        let start = window.frame
        for step in Array(1...60) + (0..<60).reversed() {
            let grown = CGFloat(step) * 8
            let size = CGSize(width: start.width + grown, height: start.height + grown * 0.4)
            window.setFrame(CGRect(origin: start.origin, size: size), display: true)
            await pause(1.0 / 60)
        }
    }

    /// Le mouvement : toujours vers l'avant, puis toujours vers l'arrière.
    private static func checkReveal(_ motion: SettingsMotion, _ host: NSView) async {
        motion.open(.module(.weather))
        await pause(0.13)
        save(host, "ouverture")
        await pause(0.8)
        expect(motion.reveal == 1, "page ouverte")
        // Trois ouvertures très rapides : on finit bien sur la dernière.
        for page in [SettingsPage.general, .style, .alerts] { motion.open(page); await pause(0.08) }
        await pause(0.8)
        expect(motion.page == .alerts && motion.isOpen && motion.reveal == 1, "ouvertures rapides : dernière page")
        motion.close()
        await pause(0.7)
    }

    private static func measure(_ name: String, _ action: () async -> Void) async {
        let meter = FrameMeter()
        meter.start()
        await action()
        meter.stop()
        let sorted = meter.busy.sorted()
        guard !sorted.isEmpty else { return }
        let late = sorted.filter { $0 > frameBudget }.count
        func text(_ value: Double) -> String { String(format: "%.1f", value) }
        print(
            "fluidité \(name) : images \(sorted.count), médiane \(text(sorted[sorted.count / 2])) ms,",
            "p95 \(text(sorted[sorted.count * 95 / 100])) ms, pire \(text(sorted.last ?? 0)) ms, en retard \(late)", meter.late.joined(separator: " · "))
    }
}
#endif
