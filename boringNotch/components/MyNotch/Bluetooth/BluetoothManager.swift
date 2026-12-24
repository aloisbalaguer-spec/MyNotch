//
//  BluetoothManager.swift
//  MyNotch
//
//  Les appareils connectés et leur batterie, d'après le rapport système de macOS.
//

import CoreAudio
import Defaults
import Foundation
import SwiftUI
import os

enum BluetoothLayout: String, CaseIterable, Identifiable, Defaults.Serializable {
    case bars, rings

    var id: String { rawValue }
    var label: LocalizedStringKey { self == .bars ? "Bars" : "Rings" }
}

extension Defaults.Keys {
    static let showBluetooth = Key<Bool>("showBluetooth", default: true)
    static let bluetoothLayout = Key<BluetoothLayout>("bluetoothLayout", default: .bars)
    static let showDeviceLevel = Key<Bool>("showDeviceLevel", default: true)
    static let showDeviceName = Key<Bool>("showDeviceName", default: true)
    static let hiddenDevices = Key<[String]>("hiddenDevices", default: [])
    static let showBluetoothNotice = Key<Bool>("showBluetoothNotice", default: true)
}

struct BluetoothDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String
    /// 0 à 100 ; absent si l'appareil ne donne pas sa batterie à macOS.
    let level: Int?

    static let lowLevel = 20

    var icon: String {
        let name = name.lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        switch kind {
        case "Headphones", "Headset": return "headphones"
        case "Keyboard": return "keyboard"
        case "Mouse": return "magicmouse"
        case "Trackpad": return "rectangle.and.hand.point.up.left"
        case "Speaker", "Speakers": return "hifispeaker"
        case "Gamepad", "Joystick": return "gamecontroller"
        case "MobilePhone", "Phone": return "iphone"
        default: return "dot.radiowaves.left.and.right"
        }
    }

    static let samples = [
        BluetoothDevice(id: "1", name: "AirPods Pro", kind: "Headphones", level: 94),
        BluetoothDevice(id: "2", name: String(localized: "Keyboard"), kind: "Keyboard", level: 61),
        BluetoothDevice(id: "3", name: String(localized: "Mouse"), kind: "Mouse", level: 18),
    ]

    /// Lit la partie « connectés » du rapport de macOS.
    static func connected(in report: Data) throws -> [BluetoothDevice] {
        guard let root = try JSONSerialization.jsonObject(with: report) as? [String: Any],
            let sections = root["SPBluetoothDataType"] as? [[String: Any]]
        else { throw CocoaError(.fileReadCorruptFile) }
        return sections
            .flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }
            .flatMap { $0 }
            .compactMap { name, value in
                guard let details = value as? [String: Any] else { return nil }
                return BluetoothDevice(
                    id: details["device_address"] as? String ?? name, name: name,
                    kind: details["device_minorType"] as? String ?? "", level: level(in: details))
            }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// Pour des écouteurs séparés, le moins chargé des deux ; le boîtier ne compte pas.
    private static func level(in details: [String: Any]) -> Int? {
        func percent(_ key: String) -> Int? {
            guard let text = details["device_batteryLevel" + key] as? String,
                let value = Int(text.filter(\.isNumber)), (0...100).contains(value)
            else { return nil }
            return value
        }
        return percent("Main") ?? [percent("Left"), percent("Right")].compactMap { $0 }.min()
    }
}

@MainActor
@Observable
final class BluetoothManager {
    static let shared = BluetoothManager()

    private(set) var devices: [BluetoothDevice] = []

    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var audioTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: bundleIdentifier, category: "bluetooth")

    private var isNeeded: Bool { Defaults[.showBluetooth] || Defaults[.showBluetoothNotice] }

    func start() {
        // Un casque qui se connecte change les sorties audio : annonce immédiate, sans attendre la minute.
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) {
            [weak self] _, _ in
            MainActor.assumeIsolated { self?.audioDevicesChanged() }
        }
        // ponytail: relevé chaque minute, un clavier ou une souris s'annonce donc avec un léger
        // retard ; passer aux notifications IOBluetooth (autorisation à demander) si c'est gênant.
        loop = Task { [weak self] in
            while !Task.isCancelled {
                if self?.isNeeded == true { await self?.refresh() }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func audioDevicesChanged() {
        guard isNeeded else { return }
        audioTask?.cancel()
        audioTask = Task { [weak self] in
            // La batterie n'arrive qu'un instant après la connexion.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        guard let report = await XPCHelperClient.shared.bluetoothReport() else {
            return logger.error("Rapport Bluetooth indisponible")
        }
        do {
            update(try BluetoothDevice.connected(in: report))
        } catch {
            logger.error("Rapport Bluetooth illisible : \(error.localizedDescription)")
        }
    }

    func update(_ current: [BluetoothDevice]) {
        let known = Set(devices.map(\.id)), hidden = Set(Defaults[.hiddenDevices])
        let isFirst = !hasLoaded
        hasLoaded = true
        if devices != current { devices = current }
        // Au lancement, les appareils déjà connectés ne sont pas une nouvelle.
        guard !isFirst, Defaults[.showBluetoothNotice],
            let new = current.first(where: { !known.contains($0.id) && !hidden.contains($0.id) })
        else { return }
        BoringViewCoordinator.shared.announce(
            NotchNotice(
                icon: new.icon, title: new.name,
                detail: new.level.map { "\($0) %" } ?? String(localized: "Connected")),
            for: 3)
    }
}
