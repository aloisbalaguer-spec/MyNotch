//
//  BluetoothPane.swift
//  MyNotch
//

import Defaults
import SwiftUI

struct BluetoothPane: View {
    private let bluetooth = BluetoothManager.shared
    @Default(.bluetoothLayout) private var layout
    @Default(.hiddenDevices) private var hidden
    @Environment(\.isNotchPreview) private var isPreview
    @Environment(\.notchScale) private var scale

    private var devices: [BluetoothDevice] {
        let shown = bluetooth.devices.filter { !hidden.contains($0.id) }
        return shown.isEmpty && isPreview ? BluetoothDevice.samples : shown
    }

    var body: some View {
        Group {
            if devices.isEmpty {
                NotchEmptyPane(icon: "airpodspro", message: "No device connected")
            } else if layout == .rings {
                HStack {
                    ForEach(devices.prefix(5)) { DeviceRing(device: $0).frame(maxWidth: .infinity) }
                }
                .frame(maxHeight: .infinity)
            } else {
                ViewThatFits(in: .vertical) {
                    bars
                    ScrollView(.vertical) { bars }.scrollIndicators(.never)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .task { if !isPreview { await bluetooth.refresh() } }
    }

    private var bars: some View {
        VStack(spacing: 15 * scale) { ForEach(devices) { DeviceBar(device: $0) } }
    }
}

private struct DeviceBar: View {
    let device: BluetoothDevice
    @Default(.showDeviceLevel) private var showLevel
    @Default(.showDeviceName) private var showName
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: device.icon).font(.system(size: 17 * scale)).frame(width: 24 * scale)
                .accessibilityHidden(showName)
            if showName {
                Text(verbatim: device.name).font(.system(size: 13 * scale, weight: .bold)).lineLimit(1)
                    .frame(width: 150 * scale, alignment: .leading)
            }
            if let level = device.level {
                Capsule().fill(NotchTheme.track).frame(height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule().fill(device.color(accent)).frame(width: geo.size.width * Double(level) / 100)
                        }
                    }
                    .accessibilityHidden(true)
                if showLevel { DeviceLevel(level: level, size: 13).frame(width: 48 * scale, alignment: .trailing) }
            } else {
                Text("Connected").font(.system(size: 13 * scale)).foregroundStyle(NotchTheme.secondary)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DeviceRing: View {
    let device: BluetoothDevice
    @Default(.showDeviceLevel) private var showLevel
    @Default(.showDeviceName) private var showName
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    var body: some View {
        VStack(spacing: 7 * scale) {
            ZStack {
                NotchRing(
                    fraction: Double(device.level ?? 0) / 100, color: device.color(accent), lineWidth: 6 * scale)
                VStack(spacing: 2) {
                    Image(systemName: device.icon).font(.system(size: 21 * scale))
                    if showLevel, let level = device.level { DeviceLevel(level: level, size: 12) }
                }
            }
            .frame(width: 84 * scale, height: 84 * scale)
            if showName {
                Text(verbatim: device.name).font(.system(size: 12 * scale))
                    .foregroundStyle(NotchTheme.secondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DeviceLevel: View {
    let level: Int
    let size: CGFloat
    @Environment(\.notchScale) private var scale

    var body: some View {
        Text(verbatim: "\(level) %")
            .font(.system(size: size * scale, weight: .semibold).monospacedDigit())
            .fixedSize()
    }
}

private extension BluetoothDevice {
    func color(_ accent: Color) -> Color { (level ?? 100) < Self.lowLevel ? NotchTheme.negative : accent }
}
