//
//  WindowsPage.swift
//  MyNotch
//
//  Page Fenêtres : ranger les fenêtres depuis l'encoche.
//

import Defaults
import SwiftUI

struct WindowsPage: View {
    @Default(.snapWindows) private var isOn
    @Default(.snapGap) private var gap
    @State private var isAuthorized = false

    var body: some View {
        SettingsCard {
            SettingsToggle(
                "Arrange windows", detail: "Grab a window by its title and bring it to the notch", key: .snapWindows)
            if !isAuthorized {
                SettingsRow(title: "Accessibility permission", detail: "Without it, macOS lets no app move a window") {
                    NotchCapsuleButton(title: "Allow accessibility") {
                        XPCHelperClient.shared.requestAccessibilityAuthorization()
                    }
                }
            }
            Group {
                SettingsSlider(
                    title: "Space between windows", value: Binding(get: { CGFloat(gap) }, set: { gap = Double($0) }),
                    range: 0...20, step: 1, valueText: "\(Int(gap)) pt")
                SettingsToggle(
                    "Suggest the next window", detail: "To fill the zones still free", key: .snapSuggests)
            }
            .disabled(!isOn || !isAuthorized)
            .opacity(isOn && isAuthorized ? 1 : 0.45)
        }
        .task { isAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        .onAppear { XPCHelperClient.shared.startMonitoringAccessibilityAuthorization() }
        .onDisappear { XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { note in
            if let granted = note.userInfo?["granted"] as? Bool { isAuthorized = granted }
        }
    }
}
