//
//  BoringHeader.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//  Refait pour MyNotch.
//

import Defaults
import SwiftUI

/// En-tête de l'encoche ouverte : onglets (ou titre) à gauche, état et boutons à droite.
struct BoringHeader<Leading: View>: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @Default(.showMirror) private var showMirror
    @Default(.settingsIconInNotch) private var settingsIconInNotch
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.profileButtonInNotch) private var profileButtonInNotch
    @Default(.notchProfiles) private var profiles
    @Default(.activeProfileID) private var activeProfileID
    @ViewBuilder let leading: () -> Leading

    private let update = SoftwareUpdate.shared

    private var hasPhysicalNotch: Bool {
        (NSScreen.screen(withUUID: vm.screenUUID ?? "")?.safeAreaInsets.top ?? 0) > 0
    }

    var body: some View {
        HStack(spacing: 0) {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            // Rien ne doit passer derrière l'encoche physique.
            if hasPhysicalNotch { Color.clear.frame(width: vm.closedNotchSize.width) }
            trailing.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.top, 3)
    }

    private var trailing: some View {
            HStack(spacing: 3) {
                if showBatteryIndicator {
                    BoringBatteryView(
                        isCharging: batteryModel.isCharging,
                        isInLowPowerMode: batteryModel.isInLowPowerMode,
                        isPluggedIn: batteryModel.isPluggedIn,
                        levelBattery: batteryModel.levelBattery,
                        maxCapacity: batteryModel.maxCapacity,
                        timeToFullCharge: batteryModel.timeToFullCharge
                    )
                    .padding(.trailing, 6)
                }
                if showMirror {
                    headerButton("web.camera", "Mirror") { vm.toggleCameraPreview() }
                }
                if profileButtonInNotch, profiles.count > 1,
                    let active = profiles.first(where: { $0.id == activeProfileID })
                {
                    headerButton(active.icon, "Change profile", action: NotchProfiles.activateNext)
                        .accessibilityValue(Text(active.name))
                }
                if settingsIconInNotch {
                    headerButton("gearshape.fill", "Settings") {
                        DispatchQueue.main.async { SettingsWindowController.shared.showWindow() }
                    }
                    .overlay(alignment: .topTrailing) {
                        if update.isAvailable {
                            Circle().fill(UpdateStyle.color).frame(width: 7, height: 7).padding(3)
                                .allowsHitTesting(false).transition(.scale.combined(with: .opacity))
                        }
                    }
                    .animation(.smooth(duration: 0.3), value: update.isAvailable)
                    .accessibilityValue(update.isAvailable ? Text("New version ready") : Text(verbatim: ""))
                }
            }
    }

    private func headerButton(
        _ icon: String, _ label: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        NotchIconButton(icon: icon, label: label, diameter: 26, iconSize: TextSize.body, tint: NotchTheme.secondary,
            action: action)
    }
}
