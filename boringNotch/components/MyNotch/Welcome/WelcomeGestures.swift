//
//  WelcomeGestures.swift
//  MyNotch
//
//  Trois gestes montrés en boucle ; ils se regardent, sans rien demander.
//

import SwiftUI

struct WelcomeGestures: View {
    var body: some View {
        WelcomeLayout(
            title: "Three gestures to know", detail: "Opening on hover or on click is up to you, in the settings."
        ) {
            HStack(spacing: 8) {
                demo("Open", "Hover over the notch", period: 4, still: 0.55) { OpenDemo(time: $0) }
                demo("Change tab", "Swipe with two fingers", period: 4.6, still: 0.28) { SwipeDemo(time: $0) }
                demo("Close", "Two fingers up", period: 4, still: 0.2) { CloseDemo(time: $0) }
            }
        }
    }

    private func demo<Scene: View>(
        _ title: LocalizedStringKey, _ detail: LocalizedStringKey, period: Double, still: Double,
        @ViewBuilder scene: @escaping (Double) -> Scene
    ) -> some View {
        VStack(spacing: 1) {
            DemoLoop(period: period, still: still, scene: scene)
                .frame(height: 78)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(
                        colors: [Color(rgb: 0x31507F), Color(rgb: 0x1B2A45)], startPoint: .topLeading,
                        endPoint: .bottomTrailing))
                .clipped()
                .padding(.bottom, 7)
                .accessibilityHidden(true)
            Text(title).font(.system(size: TextSize.body, weight: .semibold))
            Text(detail).font(.system(size: TextSize.caption)).foregroundStyle(NotchTheme.secondary)
        }
        .lineLimit(1)
        .padding(.bottom, 9)
        .background(NotchTheme.tile)
        .clipShape(RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Rejoue la scène en boucle ; une image fixe si les animations sont réduites.
private struct DemoLoop<Scene: View>: View {
    let period: Double
    let still: Double
    let scene: (Double) -> Scene

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            scene(reduceMotion ? still : seconds.truncatingRemainder(dividingBy: period) / period)
        }
    }
}

/// Valeur le long d'une boucle : (instant de 0 à 1, valeur), avec un ralenti à l'arrivée.
struct GestureTrack {
    let keys: [(at: Double, value: Double)]

    init(_ keys: (at: Double, value: Double)...) { self.keys = keys }

    func callAsFunction(_ time: Double) -> CGFloat {
        guard let end = keys.firstIndex(where: { $0.at >= time }) else { return keys.last?.value ?? 0 }
        guard end > 0 else { return keys[0].value }
        let from = keys[end - 1], to = keys[end]
        let part = (time - from.at) / max(to.at - from.at, 0.0001)
        return from.value + (to.value - from.value) * (1 - pow(1 - part, 3))
    }
}

// MARK: - Scènes

private struct MiniNotch<Content: View>: View {
    /// 0 fermée, 1 ouverte.
    let opening: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: 122, height: 42)
            .opacity(opening)
            .frame(width: 46 + 76 * opening, height: 10 + 32 * opening, alignment: .top)
            .clipped()
            .padding(.horizontal, 4)
            .background(.black)
            .clipShape(NotchShape(topCornerRadius: 4, bottomCornerRadius: 6 + 7 * opening))
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

private extension MiniNotch where Content == MiniLines {
    init(opening: CGFloat) { self.init(opening: opening) { MiniLines() } }
}

private struct MiniLines: View {
    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: Radius.tiny).fill(.tint).frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(NotchTheme.text).frame(width: 52, height: 4)
                Capsule().fill(NotchTheme.track).frame(width: 68, height: 4)
            }
        }
        .padding(.top, 6)
    }
}

private struct Finger: View {
    var body: some View {
        Circle().fill(.white.opacity(0.92)).frame(width: 14, height: 14)
            .padding(4).background(Circle().fill(.white.opacity(0.22)))
    }
}

private struct OpenDemo: View {
    let time: Double
    private static let opening = GestureTrack((0, 0), (0.26, 0), (0.4, 1), (0.82, 1), (0.95, 0), (1, 0))
    private static let approach = GestureTrack((0, 0), (0.24, 1), (0.78, 1), (1, 0))

    var body: some View {
        let approach = Self.approach(time)
        ZStack {
            MiniNotch(opening: Self.opening(time))
            Finger().offset(x: 34 * (1 - approach), y: 24 - 44 * approach)
        }
    }
}

private struct SwipeDemo: View {
    let time: Double
    private static let page = GestureTrack((0, 0), (0.18, 0), (0.36, 1), (0.54, 1), (0.72, 2), (0.9, 2), (1, 0))
    private static let drag = GestureTrack((0, 0), (0.18, 0), (0.36, 1), (0.45, 1), (0.46, 0), (0.54, 0), (0.72, 1), (1, 1))
    private static let touch = GestureTrack(
        (0, 1), (0.36, 1), (0.42, 0), (0.46, 0), (0.54, 1), (0.72, 1), (0.8, 0), (1, 0))

    var body: some View {
        let page = Self.page(time)
        ZStack {
            MiniNotch(opening: 1) {
                VStack(spacing: 4) {
                    HStack(spacing: 6) { ForEach(0..<3, id: \.self) { _ in Capsule().fill(NotchTheme.track).frame(width: 14, height: 5) } }
                        .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 14, height: 5).offset(x: 20 * page) }
                    HStack(spacing: 0) {
                        ForEach(["music.note", "calendar", "timer"], id: \.self) {
                            Image(systemName: $0).font(.system(size: TextSize.title, weight: .medium)).foregroundStyle(.tint).frame(width: 122)
                        }
                    }
                    .offset(x: 122 * (1 - page))
                }
                .padding(.top, 6)
            }
            HStack(spacing: -2) { Finger(); Finger() }
                .offset(x: 26 - 52 * Self.drag(time), y: 24)
                .opacity(Self.touch(time))
        }
    }
}

private struct CloseDemo: View {
    let time: Double
    private static let opening = GestureTrack((0, 1), (0.3, 1), (0.46, 0), (0.84, 0), (1, 1))
    private static let drag = GestureTrack((0, 0), (0.24, 0), (0.44, 1), (0.86, 1), (0.87, 0), (1, 0))
    private static let touch = GestureTrack((0, 1), (0.44, 1), (0.54, 0), (0.88, 0), (1, 1))

    var body: some View {
        ZStack {
            MiniNotch(opening: Self.opening(time))
            HStack(spacing: -2) { Finger(); Finger() }
                .offset(y: 24 - 34 * Self.drag(time)).opacity(Self.touch(time))
        }
    }
}
