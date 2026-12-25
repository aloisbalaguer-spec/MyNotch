//
//  sizeMatters.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 05/08/24.
//

import Defaults
import Foundation
import SwiftUI

let downloadSneakSize: CGSize = .init(width: 65, height: 1)
let batterySneakSize: CGSize = .init(width: 160, height: 1)

let shadowPadding: CGFloat = 20
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 28), closed: (top: 6, bottom: 14))

enum NotchMetrics {
    /// Hauteur d'un panneau à l'échelle 1.
    static let paneHeight: CGFloat = 142
    /// Marges au-dessus (8) et au-dessous (16) du panneau.
    private static let paneMargins: CGFloat = 24
    private static let minimumHeaderHeight: CGFloat = 36
    /// Plus haute barre de menus prévue (l'encoche physique en fait 32 à 38).
    static let maximumHeaderHeight: CGFloat = 48

    static func headerHeight(closedHeight: CGFloat) -> CGFloat {
        min(max(minimumHeaderHeight, closedHeight), maximumHeaderHeight)
    }

    /// Taille du panneau ouvert, évasements du haut compris.
    static func openSize(panel: PanelSize, tabBar: TabBarStyle, closedHeight: CGFloat) -> CGSize {
        CGSize(
            width: panel.width + 2 * cornerRadiusInsets.opened.top,
            height: headerHeight(closedHeight: closedHeight) + tabBar.extraHeight
                + ((paneHeight + paneMargins) * panel.scale).rounded())
    }

    /// Le plus grand panneau possible : la fenêtre ne change jamais de taille.
    static let largestOpenSize = openSize(
        panel: .large, tabBar: .bottom, closedHeight: maximumHeaderHeight)
}

@MainActor func openNotchSize(screenUUID: String? = nil) -> CGSize {
    NotchMetrics.openSize(
        panel: Defaults[.panelSize], tabBar: Defaults[.tabBarStyle],
        closedHeight: getClosedNotchSize(screenUUID: screenUUID).height)
}

let windowSize: CGSize = .init(
    width: NotchMetrics.largestOpenSize.width + 2 * shadowPadding,
    height: max(NotchMetrics.largestOpenSize.height, NotchMetrics.maximumHeaderHeight + Welcome.maximumHeight)
        + shadowPadding)

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 13.0, closed: 4.0)
    static let size = (opened: CGSize(width: 90, height: 90), closed: CGSize(width: 20, height: 20))
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }
    
    if let screen = selectedScreen {
        return screen.frame
    }
    
    return nil
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    // Default notch size, to avoid using optionals
    var notchHeight: CGFloat = Defaults[.nonNotchHeight]
    var notchWidth: CGFloat = 185

    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }

    // Check if the screen is available
    if let screen = selectedScreen {
        // Calculate and set the exact width of the notch
        if let topLeftNotchpadding: CGFloat = screen.auxiliaryTopLeftArea?.width,
           let topRightNotchpadding: CGFloat = screen.auxiliaryTopRightArea?.width
        {
            notchWidth = screen.frame.width - topLeftNotchpadding - topRightNotchpadding + 4
        }

        // Check if the Mac has a notch
        if screen.safeAreaInsets.top > 0 {
            // This is a display WITH a notch - use notch height settings
            notchHeight = Defaults[.notchHeight]
            if Defaults[.notchHeightMode] == .matchRealNotchSize {
                notchHeight = screen.safeAreaInsets.top
            } else if Defaults[.notchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        } else {
            // This is a display WITHOUT a notch - use non-notch height settings
            notchHeight = Defaults[.nonNotchHeight]
            if Defaults[.nonNotchHeightMode] == .matchMenuBar {
                notchHeight = screen.frame.maxY - screen.visibleFrame.maxY
            }
        }
    }

    return .init(width: notchWidth, height: notchHeight)
}
