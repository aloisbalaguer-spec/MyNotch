//
//  SnapWindows.swift
//  MyNotch
//
//  Les fenêtres ouvertes à l'écran, telles que macOS les annonce. Leur contenu n'est jamais lu.
//

import AppKit

/// Coordonnées de macOS : origine en haut à gauche de l'écran principal.
struct SnapWindow: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let app: String
    let bounds: CGRect
    /// Ajouté quand deux fenêtres viennent de la même app.
    var title: String?

    @MainActor var icon: NSImage? { NSRunningApplication(processIdentifier: pid)?.icon }
}

@MainActor
enum SnapWindows {
    private static let smallest = CGSize(width: 160, height: 120)

    /// De la plus en avant à la plus en arrière.
    static func visible() -> [SnapWindow] {
        list([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            .filter { $0.pid != ProcessInfo.processInfo.processIdentifier }
    }

    static func window(_ id: CGWindowID) -> SnapWindow? { list(.optionIncludingWindow, id).first { $0.id == id } }

    static func window(at point: CGPoint) -> SnapWindow? {
        visible().first { $0.bounds.insetBy(dx: -4, dy: -4).contains(point) }
    }

    /// Celles qu'on peut proposer sur cet écran.
    static func others(on screen: NSScreen, except placed: Set<CGWindowID>) -> [SnapWindow] {
        let area = flipped(screen.frame)
        return visible().filter { window in
            !placed.contains(window.id) && window.bounds.width >= smallest.width && window.bounds.height >= smallest.height
                && area.contains(CGPoint(x: window.bounds.midX, y: window.bounds.midY))
        }
    }

    /// Passe des coordonnées d'AppKit (origine en bas) à celles des fenêtres (origine en haut), et inversement.
    static func flipped(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func flipped(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: primaryHeight - point.y) }

    private static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    private static func list(_ options: CGWindowListOption, _ id: CGWindowID) -> [SnapWindow] {
        guard let windows = CGWindowListCopyWindowInfo(options, id) as? [[CFString: Any]] else { return [] }
        return windows.compactMap { info in
            guard (info[kCGWindowLayer] as? Int) == 0, (info[kCGWindowAlpha] as? Double ?? 1) > 0,
                let id = info[kCGWindowNumber] as? CGWindowID, let pid = info[kCGWindowOwnerPID] as? pid_t,
                let frame = info[kCGWindowBounds] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: frame)
            else { return nil }
            return SnapWindow(id: id, pid: pid, app: info[kCGWindowOwnerName] as? String ?? "", bounds: bounds)
        }
    }
}
