//
//  NoticeDrop.swift
//  MyNotch
//
//  Encoche fermée, en verre : l'encoche ne bouge pas, l'annonce se détache dessous comme une goutte.
//

import Defaults
import SwiftUI

/// Ce qui pend sous l'encoche fermée : le niveau réglé au clavier, sinon l'annonce en cours.
struct NoticeDropArea: View {
    let level: sneakPeek?
    let notice: NotchNotice?
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Superposées : pendant un échange, l'ancienne goutte ne pousse pas la nouvelle.
        ZStack(alignment: .top) {
            if let level {
                hanging(LevelBubble(type: level.type, value: level.value, percentage: .showClosedNotchHUDPercentage),
                        in: AnyShape(Capsule()), isShort: true)
            } else if let notice {
                hanging(NoticeDrop(notice: notice), in: NoticeDrop.shape(of: notice), isShort: false).id(notice.subject)
            }
        }
    }

    @ViewBuilder
    private func hanging(_ drop: some View, in shape: AnyShape, isShort: Bool) -> some View {
        let bubble = drop.environment(\.hangsFromNotch, true)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .padding(.top, NoticeDrop.gap)
            // Presque transparent : la souris traverse l'écart sans lâcher l'annonce.
            .background(Color.black.opacity(0.01))
        if reduceMotion {
            bubble.modifier(WaterDrop(progress: 1, resting: shape)).transition(.opacity)
        } else {
            bubble.transition(WaterDropTransition(resting: shape, isShort: isShort))
        }
    }
}

struct NoticeDrop: View {
    static let gap: CGFloat = 12
    private static let height: CGFloat = 66
    private static let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    static func shape(of notice: NotchNotice) -> AnyShape {
        switch notice.content {
        case .event, .timerEnd: AnyShape(cardShape)
        case .line, .track: AnyShape(Capsule())
        }
    }

    let notice: NotchNotice

    var body: some View {
        switch notice.content {
        case .event(let event): card(width: 400) { EventNoticeBody(event: event) }
        case .timerEnd(let end): card(width: 380) { TimerEndBody(end: end) }
        case .line, .track: NoticeBubble(notice: notice)
        }
    }

    private func card(width: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 13) { content() }
            .padding(.horizontal, 18)
            .frame(width: width, height: Self.height)
            .foregroundStyle(.white)
            .modifier(RestingGlass(shape: Self.cardShape))
            .environment(\.colorScheme, .dark)
            .environment(\.noticeDetailColor, NoticeStyle.detailOnGlass)
            .accessibilityElement(children: .contain)
    }
}

enum NoticeStyle {
    /// Le gris des textes secondaires disparaît sur le verre : blanc un peu adouci.
    static let detailOnGlass = Color.white.opacity(0.82)
    /// Une capsule tout à fait opaque posée sur le verre d'Apple y laisse des traits noirs (macOS 27).
    static let solidOnGlass = 0.98
}

private struct NoticeDetailColorKey: EnvironmentKey {
    static let defaultValue = NotchTheme.secondary
}

extension EnvironmentValues {
    var noticeDetailColor: Color {
        get { self[NoticeDetailColorKey.self] }
        set { self[NoticeDetailColorKey.self] = newValue }
    }
}
