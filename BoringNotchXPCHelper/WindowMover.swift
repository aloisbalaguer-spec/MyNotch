//
//  WindowMover.swift
//  BoringNotchXPCHelper
//
//  Déplace une fenêtre d'une autre app, avec l'autorisation d'Accessibilité donnée à MyNotch.
//

import ApplicationServices
import Foundation

enum WindowMover {
    private typealias WindowIDGetter = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    /// Le seul lien entre une fenêtre à l'écran et son élément d'accessibilité ; absent, on compare les cadres.
    private static let windowID: WindowIDGetter? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: WindowIDGetter.self) }

    /// Le cadre obtenu, qui peut dépasser celui demandé si la fenêtre a une taille minimale ; nil si elle a refusé.
    static func place(_ id: CGWindowID, of pid: pid_t, in frame: CGRect, raises: Bool) -> CGRect? {
        let isValid = [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite)
        guard AXIsProcessTrusted(), isValid, frame.width > 1, frame.height > 1, let window = window(id, of: pid) else { return nil }
        let app = application(pid)
        // Ce mode anime chaque changement de taille et fausse le résultat.
        let enhanced = "AXEnhancedUserInterface" as CFString
        let wasEnhanced = value(enhanced, of: app) as? Bool == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanFalse) }
        defer { if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced, kCFBooleanTrue) } }

        // Taille, place, puis taille : d'un écran à l'autre, la première est bornée par l'écran de départ.
        set(frame.size, kAXSizeAttribute, .cgSize, on: window)
        let isMoved = set(frame.origin, kAXPositionAttribute, .cgPoint, on: window)
        set(frame.size, kAXSizeAttribute, .cgSize, on: window)
        if raises {
            AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        return isMoved ? self.frame(of: window) : nil
    }

    static func title(_ id: CGWindowID, of pid: pid_t) -> String? {
        guard AXIsProcessTrusted(), let window = window(id, of: pid) else { return nil }
        return value(kAXTitleAttribute as CFString, of: window) as? String
    }

    // MARK: Accessibilité

    private static func application(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        // Une app bloquée ne doit pas bloquer l'assistant.
        AXUIElementSetMessagingTimeout(app, 1)
        return app
    }

    private static func window(_ id: CGWindowID, of pid: pid_t) -> AXUIElement? {
        guard pid > 0, let windows = value(kAXWindowsAttribute as CFString, of: application(pid)) as? [AXUIElement] else { return nil }
        if let windowID {
            return windows.first { window in
                var found: CGWindowID = 0
                return windowID(window, &found) == .success && found == id
            }
        }
        guard let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[CFString: Any]])?.first,
            let bounds = (info[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
        else { return nil }
        return windows.first { window in
            guard let frame = frame(of: window) else { return false }
            return abs(frame.minX - bounds.minX) < 2 && abs(frame.minY - bounds.minY) < 2 && abs(frame.width - bounds.width) < 2
        }
    }

    private static func value(_ attribute: CFString, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute, &value) == .success ? value : nil
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let place = value(kAXPositionAttribute as CFString, of: window), CFGetTypeID(place) == AXValueGetTypeID(),
            let extent = value(kAXSizeAttribute as CFString, of: window), CFGetTypeID(extent) == AXValueGetTypeID(),
            AXValueGetValue(place as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    @discardableResult
    private static func set<T>(_ value: T, _ attribute: String, _ type: AXValueType, on window: AXUIElement) -> Bool {
        var value = value
        guard let boxed = AXValueCreate(type, &value) else { return false }
        return AXUIElementSetAttributeValue(window, attribute as CFString, boxed) == .success
    }
}
