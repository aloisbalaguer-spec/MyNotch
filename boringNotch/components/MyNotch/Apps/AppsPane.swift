//
//  AppsPane.swift
//  MyNotch
//
//  La ruche : les apps en nid d'abeilles, qui se déforme sous la souris comme une loupe.
//

import Defaults
import SwiftUI

/// Places des icônes dans un panneau de 624 × 168.
enum HiveLayout {
    static let size = CGSize(width: 624, height: 168)
    static let icon: CGFloat = 54
    private static let reach: CGFloat = 72

    struct Place: Equatable { let center: CGPoint, scale: CGFloat }

    static func rows(_ count: Int) -> [Int] {
        if count < 1 { return [] }
        if count < 6 { return [count] }
        if count < 11 { return [count / 2, count - count / 2] }
        let side = Int((Double(count - 1) / 3).rounded(.up))
        return [side, count - 2 * side, side]
    }

    static func places(_ count: Int, pointer: CGPoint?) -> [Place] {
        let rows = rows(count)
        let force: CGFloat = pointer == nil ? 0.35 : 1
        let focus = pointer ?? CGPoint(x: size.width / 2, y: 80)
        return rows.enumerated().flatMap { row, length in
            (0..<length).map { column in
                let x = size.width / 2 + (CGFloat(column) - CGFloat(length - 1) / 2) * 62
                let y = 80 + (CGFloat(row) - CGFloat(rows.count - 1) / 2) * 51
                let dx = x - focus.x, dy = y - focus.y
                let near = exp(-(dx * dx + dy * dy) / (reach * reach))
                return Place(
                    center: CGPoint(
                        x: x + dx / reach * near * 24 * force,
                        y: min(134, max(18, y + dy / reach * near * 14 * force))),
                    scale: 0.82 - 0.08 * force * (1 - near) + 0.56 * near * force)
            }
        }
    }

    /// L'app sous le pointeur, s'il y en a une assez près.
    static func index(at point: CGPoint, count: Int) -> Int? {
        let places = places(count, pointer: point)
        let nearest = places.indices.min { distance(places[$0], point) < distance(places[$1], point) }
        return nearest.flatMap { distance(places[$0], point) < 40 ? $0 : nil }
    }

    private static func distance(_ place: Place, _ point: CGPoint) -> CGFloat {
        hypot(place.center.x - point.x, place.center.y - point.y)
    }
}

struct AppsPane: View {
    private let launcher = AppLauncher.shared
    @EnvironmentObject private var vm: BoringViewModel
    @State private var pointer: CGPoint?
    @Default(.tabBarStyle) private var tabBarStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if launcher.apps.isEmpty {
            NotchEmptyPane(
                icon: "square.grid.2x2", title: "No app chosen", message: "Pick your favorites: they open from here in one click.",
                actionTitle: "Choose"
            ) { SettingsWindowController.shared.showWindow(on: .apps) }
        } else {
            GeometryReader { geo in
                let fit = min(geo.size.width / HiveLayout.size.width, geo.size.height / HiveLayout.size.height)
                hive
                    .frame(width: HiveLayout.size.width, height: HiveLayout.size.height)
                    .scaleEffect(fit)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private var hive: some View {
        let apps = launcher.apps
        let places = HiveLayout.places(apps.count, pointer: reduceMotion ? nil : pointer)
        return GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color.clear.contentShape(Rectangle())
                ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                    icon(app).scaleEffect(places[index].scale).position(places[index].center)
                        .zIndex(places[index].scale)
                        .accessibilityAction { open(index, frame: geo.frame(in: .global), offset: nil) }
                }
                // Avec les onglets en haut, le nom n'a pas de place dans l'en-tête.
                if tabBarStyle == .icons, let app = launcher.hovered {
                    AppCaption(app: app).padding(.bottom, 2).transition(.opacity)
                }
            }
            .animation(.interactiveSpring(response: 0.24, dampingFraction: 0.86), value: pointer)
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): move(to: point)
                case .ended: move(to: nil)
                }
            }
            .onTapGesture { point in
                guard let index = HiveLayout.index(at: point, count: apps.count) else { return }
                open(index, frame: geo.frame(in: .global), offset: offset(from: point, to: index))
            }
            .onDrop(
                of: [.fileURL],
                delegate: AppDrop(
                    move: { point in
                        launcher.isReceivingFile = point != nil
                        vm.dropZoneTargeting = point != nil
                        move(to: point)
                    },
                    drop: { providers, point in
                        guard let index = HiveLayout.index(at: point, count: apps.count) else { return false }
                        vm.dropEvent = true
                        let frame = geo.frame(in: .global), offset = offset(from: point, to: index)
                        Task {
                            var files: [URL] = []
                            for provider in providers {
                                if let url = await provider.extractFileURL() { files.append(url) }
                            }
                            if !files.isEmpty { open(index, files: files, frame: frame, offset: offset) }
                        }
                        return true
                    }))
            .onDisappear { move(to: nil) }
        }
    }

    private func icon(_ app: NotchApp) -> some View {
        Image(nsImage: app.icon).resizable().interpolation(.high)
            .frame(width: HiveLayout.icon, height: HiveLayout.icon)
            .shadow(color: .black.opacity(0.45), radius: 5, y: 3)
            .overlay(alignment: .bottom) {
                if launcher.running.contains(app.id) {
                    Circle().fill(.white).frame(width: 5, height: 5).offset(y: 5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: app.name))
            .accessibilityValue(Text(launcher.state(of: app)))
            .accessibilityAddTraits(.isButton)
    }

    private func move(to point: CGPoint?) {
        pointer = point
        let hovered = point.flatMap { HiveLayout.index(at: $0, count: launcher.apps.count) }.map { launcher.apps[$0] }
        if hovered != launcher.hovered { launcher.hovered = hovered }
    }

    private func center(_ index: Int) -> CGPoint {
        HiveLayout.places(launcher.apps.count, pointer: pointer)[index].center
    }

    private func offset(from point: CGPoint, to index: Int) -> CGSize {
        CGSize(width: center(index).x - point.x, height: center(index).y - point.y)
    }

    private func open(_ index: Int, files: [URL] = [], frame: CGRect, offset: CGSize?) {
        guard launcher.apps.indices.contains(index) else { return }
        let fit = frame.width / HiveLayout.size.width
        launcher.open(
            launcher.apps[index], files: files,
            center: CGPoint(x: frame.minX + center(index).x * fit, y: frame.minY + center(index).y * fit),
            offset: offset.map { CGSize(width: $0.width * fit, height: $0.height * fit) }, reduceMotion: reduceMotion)
    }
}

/// « Notes · Déjà ouverte ».
struct AppCaption: View {
    let app: NotchApp

    var body: some View {
        HStack(spacing: 7) {
            Text(verbatim: app.name).fontWeight(.semibold)
            Text(AppLauncher.shared.state(of: app)).foregroundStyle(NotchTheme.secondary)
        }
        .font(.system(size: TextSize.body))
        .lineLimit(1)
    }
}

private struct AppDrop: DropDelegate {
    let move: (CGPoint?) -> Void
    let drop: ([NSItemProvider], CGPoint) -> Bool

    func dropEntered(info: DropInfo) { move(info.location) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        move(info.location)
        return DropProposal(operation: .copy)
    }
    func dropExited(info: DropInfo) { move(nil) }
    func performDrop(info: DropInfo) -> Bool {
        defer { move(nil) }
        return drop(info.itemProviders(for: [.fileURL]), info.location)
    }
}

/// La vague qui traverse l'encoche, partie de l'icône.
struct AppWave: View {
    private let launcher = AppLauncher.shared

    var body: some View {
        GeometryReader { geo in
            if let wave = launcher.wave {
                let frame = geo.frame(in: .global)
                Image(nsImage: wave.icon).resizable()
                    .frame(width: 120, height: 120)
                    .saturation(2).blur(radius: 22)
                    .keyframeAnimator(initialValue: Step(), trigger: wave.id) { view, step in
                        view.scaleEffect(step.scale).opacity(step.opacity)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) {
                            MoveKeyframe(0.4)
                            CubicKeyframe(9, duration: 0.95)
                        }
                        KeyframeTrack(\.opacity) {
                            MoveKeyframe(0.95)
                            CubicKeyframe(0, duration: 0.95)
                        }
                    }
                    .position(x: wave.center.x - frame.minX, y: wave.center.y - frame.minY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Step { var scale: CGFloat = 0.4, opacity: Double = 0 }
}
