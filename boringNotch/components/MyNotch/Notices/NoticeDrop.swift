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

    /// L'encoche a fini de se refermer : avant, la goutte naîtrait derrière elle.
    @State private var isSettled = false

    var body: some View {
        // Superposées : pendant un échange, l'ancienne goutte ne pousse pas la nouvelle.
        ZStack(alignment: .top) {
            if !isSettled {
                EmptyView()
            } else if let level {
                HangingDrop(shape: AnyShape(Capsule()), isShort: true) {
                    LevelBubble(type: level.type, value: level.value, percentage: .showClosedNotchHUDPercentage)
                        .onTapGesture(perform: onOpen)
                }
            } else if let notice {
                HangingDrop(shape: NoticeDrop.shape(of: notice), isShort: false) {
                    NoticeDrop(notice: notice).contentShape(Rectangle()).onTapGesture(perform: onOpen)
                }
                .id(notice.subject)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(NoticeStyle.settling))
            isSettled = true
        }
    }
}

struct NoticeDrop: View {
    static let gap: CGFloat = 12
    private static let height: CGFloat = 66
    private static let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    static func shape(of notice: NotchNotice) -> AnyShape {
        switch notice.content {
        case .event, .timerEnd, .update: AnyShape(cardShape)
        case .line, .track: AnyShape(Capsule())
        }
    }

    let notice: NotchNotice

    var body: some View {
        switch notice.content {
        case .event(let event): card(width: 400) { EventNoticeBody(event: event) }
        case .timerEnd(let end): card(width: 380) { TimerEndBody(end: end) }
        case .update(let update): card(width: 400) { UpdateNoticeBody(notice: update) }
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
    /// Le temps que l'encoche s'ouvre ou se ferme, avant qu'une annonce en sorte.
    static let settling = 0.34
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
