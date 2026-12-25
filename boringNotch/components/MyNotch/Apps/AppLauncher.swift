//
//  AppLauncher.swift
//  MyNotch
//
//  Les apps choisies : les retrouver, savoir si elles sont ouvertes, les ouvrir.
//

import AppKit
import Defaults
import SwiftUI
import os

extension Defaults.Keys {
    static let showApps = Key<Bool>("showApps", default: true)
    /// Identifiants des apps, dans l'ordre choisi : ils survivent à un déplacement de l'app.
    static let shortcutApps = Key<[String]>("shortcutApps", default: [])
}

struct NotchApp: Identifiable, Equatable {
    let id: String
    let url: URL
    let name: String
    let icon: NSImage

    static let maximum = 24

    init?(id: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        self.init(id: id, url: url)
    }

    init(id: String, url: URL) {
        self.id = id
        self.url = url
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        // Sans cela, une app du système (derrière un lien) n'a qu'une icône générique.
        icon = NSWorkspace.shared.icon(forFile: url.resolvingSymlinksInPath().path)
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.url == b.url }

    /// Les apps installées, un niveau de dossiers compris.
    static func installed() -> [NotchApp] {
        let folders = [
            "/Applications", "/System/Applications", "/System/Applications/Utilities",
            "/System/Cryptexes/App/System/Applications",
        ].map { URL(fileURLWithPath: $0) }
        let manager = FileManager.default
        func contents(_ folder: URL) -> [URL] {
            (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        }
        let entries = folders.flatMap(contents)
        let nested = entries.filter { $0.pathExtension.isEmpty && $0.hasDirectoryPath }.flatMap(contents)
        let found = (entries + nested).filter { $0.pathExtension == "app" }
            .reduce(into: [String: URL]()) { result, url in
                guard let id = Bundle(url: url)?.bundleIdentifier, result[id] == nil else { return }
                result[id] = url
            }
        return found.map { NotchApp(id: $0.key, url: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

@MainActor
@Observable
final class AppLauncher {
    static let shared = AppLauncher()

    /// Une onde aux couleurs de l'app ouverte, dans tout le fond de l'encoche.
    struct Wave: Equatable {
        let id = UUID()
        let icon: NSImage
        /// Centre de l'icône, dans les coordonnées de la fenêtre.
        let center: CGPoint
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }

    private(set) var apps: [NotchApp] = []
    private(set) var running: Set<String> = []
    private(set) var wave: Wave?
    var hovered: NotchApp?
    var isReceivingFile = false
    private(set) var problem: LocalizedStringKey?

    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var chosen: Task<Void, Never>?
    private let logger = Logger(subsystem: bundleIdentifier, category: "applications")

    private init() {
        refreshRunning()
        let center = NSWorkspace.shared.notificationCenter
        observers = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunning() }
            }
        }
        chosen = Task { [weak self] in
            for await ids in Defaults.updates(.shortcutApps) { self?.load(ids) }
        }
    }

    private func refreshRunning() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    private func load(_ ids: [String]) {
        // Une app désinstallée disparaît de la ruche, mais son choix est gardé si elle revient.
        apps = ids.prefix(NotchApp.maximum).compactMap(NotchApp.init(id:))
    }

    func state(of app: NotchApp) -> LocalizedStringKey {
        if let problem { return problem }
        if isReceivingFile { return "Open the file with this app" }
        return running.contains(app.id) ? "Already open" : "Click to open"
    }

    /// `offset` : du pointeur au centre de l'icône ; nil quand l'app est ouverte sans la souris.
    func open(_ app: NotchApp, files: [URL] = [], center: CGPoint, offset: CGSize?, reduceMotion: Bool) {
        problem = nil
        if !reduceMotion {
            wave = Wave(icon: app.icon, center: center)
            if let offset { AppFlight.start(app.icon, offset: offset) }
        }
        let configuration = NSWorkspace.OpenConfiguration()
        Task {
            do {
                if files.isEmpty {
                    _ = try await NSWorkspace.shared.openApplication(at: app.url, configuration: configuration)
                } else {
                    _ = try await NSWorkspace.shared.open(files, withApplicationAt: app.url, configuration: configuration)
                }
            } catch {
                logger.error("Ouverture impossible : \(error.localizedDescription, privacy: .public)")
                problem = files.isEmpty ? "This app could not be opened" : "This app could not open the file"
            }
        }
    }
}

/// L'icône quitte l'encoche vers le milieu de l'écran, où sa fenêtre apparaît.
@MainActor
enum AppFlight {
    private static let duration = 0.62

    static func start(_ icon: NSImage, offset: CGSize) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) else { return }
        // L'axe vertical de l'écran monte, celui de la vue descend.
        let start = CGPoint(x: mouse.x + offset.width, y: mouse.y - offset.height)
        let end = CGPoint(x: screen.frame.midX, y: screen.frame.midY)

        // ponytail: une petite fenêtre transparente par envol ; un seul panneau partagé si ça pèse un jour.
        let panel = NSPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]

        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        panel.contentView = view
        let layer = CALayer()
        let size: CGFloat = 54
        layer.contents = icon.layerContents(forContentsScale: screen.backingScaleFactor * 2)
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        func local(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x - screen.frame.minX, y: point.y - screen.frame.minY)
        }
        layer.position = local(end)
        layer.opacity = 0
        view.layer?.addSublayer(layer)
        panel.orderFrontRegardless()

        let path = CGMutablePath()
        path.move(to: local(start))
        path.addQuadCurve(to: local(end), control: CGPoint(x: local(end).x, y: local(start).y - 40))
        let move = CAKeyframeAnimation(keyPath: "position")
        move.path = path
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1
        grow.toValue = 2.6
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 0.95, 0]
        fade.keyTimes = [0, 0.55, 1]
        let group = CAAnimationGroup()
        group.animations = [move, grow, fade]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
        layer.add(group, forKey: "envol")
        Task {
            try? await Task.sleep(for: .seconds(duration + 0.05))
            panel.close()
        }
    }
}
