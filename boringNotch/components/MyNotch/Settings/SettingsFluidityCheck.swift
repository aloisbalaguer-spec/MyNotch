//
//  SettingsFluidityCheck.swift
//  MyNotch
//
//  Mesure la fluidité des changements d'onglet des réglages (Debug seulement) :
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
    private(set) var busy: [Double] = []
    private(set) var late: [String] = []
    private var origin: CFTimeInterval = 0

    func start() {
        busy = []
        late = []
        origin = CACurrentMediaTime()
        let activities = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        // Après tous les autres observateurs : le rendu de SwiftUI et de Core Animation est compté.
        observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, CFIndex.max) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                if activity == .afterWaiting {
                    self.wake = CACurrentMediaTime()
                } else if let wake = self.wake {
                    let duration = (CACurrentMediaTime() - wake) * 1000
                    self.busy.append(duration)
                    if duration > 1000.0 / 60 {
                        self.late.append(String(format: "%.1f ms à %.2f s", duration, wake - self.origin))
                    }
                    self.wake = nil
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
            await measure("clic voisin \(turn)") {
                for page in [SettingsPage.panel, .closed, .panel, .content] { motion.page = page; await pause(0.7) }
            }
            await measure("clic éloigné \(turn)") {
                for page in [SettingsPage.general, .tabs, .general, .content] { motion.page = page; await pause(0.7) }
            }
            await measure("deux doigts \(turn)") { await swipe(host) }
        }
        await checkFlight(motion, from: .tabs, to: .general)
        await checkFlight(motion, from: .general, to: .content)
        await checkFlight(motion, from: .content, to: .panel)
        // Trois clics très rapides : on finit bien sur le dernier.
        for page in [SettingsPage.general, .tabs, .alerts] { motion.page = page; await pause(0.08) }
        await pause(1.6)
        let alerts = CGFloat(SettingsPage.allCases.firstIndex(of: .alerts) ?? 0)
        expect(motion.page == .alerts && motion.progress.value == alerts, "clics rapides : dernier onglet atteint")
        motion.page = .tabs
        await pause(0.8)
        motion.page = .general
        await pause(0.06)
        save(host, "trajet")
        await pause(0.8)

        // Aperçu réduit sur une page : il l'est encore en arrivant sur les autres.
        motion.page = .content
        await pause(0.8)
        motion.scroll(.content).scroller.jump(to: 400)
        await pause(0.2)
        let height = motion.stage(for: .content, openHeight: motion.openHeight, shrinks: true).height
        for page in [SettingsPage.closed, .profiles, .general, .content] {
            motion.page = page
            await pause(0.7)
            let other = motion.stage(for: page, openHeight: motion.openHeight, shrinks: true).height
            expect(abs(other - height) < 1, "en-tête fixe en arrivant sur \(page.rawValue)")
            if page == .closed { save(host, "reduit-closed") }
        }
        expect(abs(motion.scroll(.content).offset - 400) < 1, "page quittée retrouvée au même endroit")
        window.orderOut(nil)
    }

    /// Le mouvement : toujours vers l'avant, sans saut au départ, et sans passer par les autres pages.
    private static func checkFlight(_ motion: SettingsMotion, from: SettingsPage, to: SettingsPage) async {
        motion.page = from
        await pause(0.8)
        let pages = SettingsPage.allCases
        let start = CGFloat(pages.firstIndex(of: from) ?? 0), end = CGFloat(pages.firstIndex(of: to) ?? 0)
        var path: [CGFloat] = [], seen: Set<Int> = []
        motion.page = to
        for _ in 0..<80 {
            await pause(1.0 / 120)
            path.append((motion.progress.value - start) / (end - start))
            seen.insert(motion.progress.nearest)
        }
        let moving = path.filter { $0 > 0 && $0 < 1 }
        print("trajet \(from.rawValue) → \(to.rawValue) :", moving.map { String(format: "%.2f", $0) }.joined(separator: " "))
        expect(zip(path, path.dropFirst()).allSatisfy { $0 <= $1 + 0.001 }, "trajet \(to.rawValue) sans retour en arrière")
        expect(path.last == 1, "trajet \(to.rawValue) arrivé")
        expect(seen.isSubset(of: [Int(start), Int(end)]), "trajet \(to.rawValue) direct")
    }

    /// Déplace les pages comme un doigt : une position par image, d'un bord à l'autre et retour.
    private static func swipe(_ host: NSView) async {
        guard let scroll = horizontalScrolls(in: host).max(by: { $0.frame.width < $1.frame.width }) else {
            return expect(false, "défilement des pages trouvé")
        }
        let width = scroll.contentView.bounds.width, start = scroll.contentView.bounds.minX
        for step in 0...240 {
            let phase = sin(Double(step) / 240 * 2 * .pi)
            scroll.contentView.scroll(to: CGPoint(x: max(0, start + width * phase), y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            await pause(1.0 / 60)
        }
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
