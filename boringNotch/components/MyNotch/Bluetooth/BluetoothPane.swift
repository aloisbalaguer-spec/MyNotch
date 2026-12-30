//
//  BluetoothPane.swift
//  MyNotch
//
//  La constellation : le Mac au centre, ses appareils autour, un signal qui circule entre eux.
//

import Defaults
import SwiftUI

struct BluetoothPane: View {
    private let bluetooth = BluetoothManager.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @Default(.hiddenDevices) private var hidden
    @Environment(\.isNotchPreview) private var isPreview

    private var devices: [BluetoothDevice] {
        let shown = bluetooth.devices.filter { !hidden.contains($0.id) }
        return shown.isEmpty && isPreview ? BluetoothDevice.samples : shown
    }

    var body: some View {
        Constellation(
            devices: Array(devices.prefix(ConstellationLayout.maximum)), macLevel: Int(battery.levelBattery),
            isCharging: battery.isCharging)
            .task { if !isPreview { await bluetooth.refresh() } }
    }
}

/// Places des appareils, dans un cadre de 624 × 168 : alternées à gauche et à droite du Mac.
enum ConstellationLayout {
    static let size = CGSize(width: 624, height: 168)
    static let maximum = 6
    static let center = CGPoint(x: 312, y: 78)

    static func places(_ count: Int) -> [CGPoint] {
        let left = (count + 1) / 2, right = count / 2
        func column(_ count: Int, x: CGFloat) -> [CGPoint] {
            let gap: CGFloat = count > 2 ? 54 : 80
            return (0..<count).map { CGPoint(x: x, y: 82 + (CGFloat($0) - CGFloat(count - 1) / 2) * gap) }
        }
        let lefts = column(left, x: 144), rights = column(right, x: 480)
        return (0..<count).map { $0 % 2 == 0 ? lefts[$0 / 2] : rights[$0 / 2] }
    }

    /// Du bord du Mac au bord de l'appareil.
    static func curve(to place: CGPoint) -> (start: CGPoint, c1: CGPoint, c2: CGPoint, end: CGPoint) {
        let side: CGFloat = place.x < center.x ? -1 : 1
        return (
            CGPoint(x: center.x + 46 * side, y: center.y), CGPoint(x: center.x + 84 * side, y: center.y),
            CGPoint(x: center.x + 84 * side, y: place.y), CGPoint(x: place.x - 32 * side, y: place.y)
        )
    }

    static func point(at t: CGFloat, to place: CGPoint) -> CGPoint {
        let (a, b, c, d) = curve(to: place), u = 1 - t
        func mix(_ value: (CGPoint) -> CGFloat) -> CGFloat {
            u * u * u * value(a) + 3 * u * u * t * value(b) + 3 * u * t * t * value(c) + t * t * t * value(d)
        }
        return CGPoint(x: mix(\.x), y: mix(\.y))
    }
}

private struct Constellation: View {
    let devices: [BluetoothDevice]
    let macLevel: Int
    let isCharging: Bool
    @Environment(\.notchScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var vm: BoringViewModel

    /// Le signal ne circule que si l'onglet est sous les yeux.
    private var isMoving: Bool {
        !reduceMotion && vm.pager.nearest == (NotchViews.enabled.firstIndex(of: .bluetooth) ?? -1)
    }

    var body: some View {
        let places = ConstellationLayout.places(devices.count)
        GeometryReader { geo in
            let fit = min(geo.size.width / ConstellationLayout.size.width, geo.size.height / ConstellationLayout.size.height)
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !isMoving)) { timeline in
                    Canvas { context, _ in
                        draw(context, places: places, time: timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
                .accessibilityHidden(true)
                mac.position(ConstellationLayout.center)
                ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
                    DeviceNode(device: device, isLeft: places[index].x < ConstellationLayout.center.x)
                        .position(
                            x: places[index].x + (places[index].x < ConstellationLayout.center.x ? -1 : 1) * 47,
                            y: places[index].y)
                }
                if devices.isEmpty {
                    Text("Connect headphones or a mouse: their battery will show here.").font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
                        .position(x: ConstellationLayout.center.x, y: 156)
                }
            }
            .frame(width: ConstellationLayout.size.width, height: ConstellationLayout.size.height)
            .scaleEffect(fit)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var mac: some View {
        ZStack {
            NotchRing(
                fraction: Double(macLevel) / 100, color: BluetoothDevice.color(for: macLevel), lineWidth: 6)
            VStack(spacing: 2) {
                Image(systemName: isCharging ? "laptopcomputer.and.arrow.down" : "laptopcomputer")
                    .font(.system(size: TextSize.large, weight: .medium)).frame(height: 28)
                Text(verbatim: "\(macLevel) %").font(.system(size: TextSize.title, weight: .bold).monospacedDigit())
            }
        }
        .frame(width: 92, height: 92)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("This Mac"))
    }

    private func draw(_ context: GraphicsContext, places: [CGPoint], time: TimeInterval) {
        for (index, place) in places.enumerated() {
            let curve = ConstellationLayout.curve(to: place)
            var path = Path()
            path.move(to: curve.start)
            path.addCurve(to: curve.end, control1: curve.c1, control2: curve.c2)
            context.stroke(path, with: .color(.white.opacity(0.17)), lineWidth: 1.5)
            guard isMoving else { continue }
            let duration = 2.6 + Double(index) * 0.5
            // De l'appareil vers le Mac, avec un départ et une arrivée fondus.
            let t = time.truncatingRemainder(dividingBy: duration) / duration
            let point = ConstellationLayout.point(at: CGFloat(1 - t), to: place)
            var dot = context
            dot.opacity = min(1, min(t, 1 - t) * 8)
            dot.fill(
                Path(ellipseIn: CGRect(x: point.x - 3.2, y: point.y - 3.2, width: 6.4, height: 6.4)),
                with: .color(BluetoothDevice.color(for: devices[index].level)))
        }
    }
}

private struct DeviceNode: View {
    let device: BluetoothDevice
    let isLeft: Bool
    @Default(.showDeviceLevel) private var showLevel
    @Default(.showDeviceName) private var showName

    var body: some View {
        HStack(spacing: 10) {
            if isLeft { texts }
            ring
            if !isLeft { texts }
        }
        .frame(width: 152)
        .accessibilityElement(children: .combine)
    }

    private var ring: some View {
        ZStack {
            NotchRing(
                fraction: Double(device.level ?? 0) / 100, color: BluetoothDevice.color(for: device.level),
                lineWidth: 4)
            Image(systemName: device.icon).font(.system(size: TextSize.large, weight: .medium))
        }
        .frame(width: 58, height: 58)
        .scaleEffect(0.95)
    }

    private var texts: some View {
        VStack(alignment: isLeft ? .trailing : .leading, spacing: 1) {
            if let level = device.level, showLevel {
                Text(verbatim: "\(level) %").font(.system(size: TextSize.title, weight: .bold).monospacedDigit())
            }
            if showName {
                Text(verbatim: device.name).font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
                    .lineLimit(2).multilineTextAlignment(isLeft ? .trailing : .leading)
            }
            if let parts = device.partsText {
                Text(verbatim: parts).font(.system(size: TextSize.caption).monospacedDigit())
                    .foregroundStyle(NotchTheme.secondary).lineLimit(1)
            }
        }
        .frame(width: 84, alignment: isLeft ? .trailing : .leading)
    }
}

extension BluetoothDevice {
    /// Vert, rouge quand la batterie est faible, gris si l'appareil ne dit rien.
    static func color(for level: Int?) -> Color {
        guard let level else { return .white.opacity(0.6) }
        return level < lowLevel ? Color(rgb: 0xFF5147) : Color(rgb: 0x3DD068)
    }
}
