//
//  UnderNotchBar.swift
//  MyNotch
//
//  Sous l'encoche ouverte : la barre « En bas », qui devient l'annonce le temps de la lire.
//  Sans barre (onglets en haut), l'annonce tombe de l'encoche comme lorsqu'elle est fermée.
//

import Defaults
import SwiftUI

struct UnderNotchBar: View {
    @ObservedObject var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    private let notices = NoticeCenter.shared
    private let glass = OpenNotchGlass()
    @EnabledModules private var modules
    @Default(.tabBarStyle) private var style
    @Default(.showOpenNotchHUD) private var showLevels
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// L'encoche a fini de s'ouvrir.
    @State private var isSettled = false
    /// La souris est sur les onglets : une annonce ne les retire pas de dessous elle.
    @State private var isBarOpen = false
    /// Ce que la barre est devenue ; gardé pendant qu'elle redevient la barre.
    @State private var shown: UnderNotice?
    @State private var progress = 0.0
    @State private var barSize = CGSize.zero
    @State private var noticeSize = CGSize.zero

    private var hasBar: Bool { style == .bottom && !modules.isEmpty }

    private var target: UnderNotice? {
        guard isSettled else { return nil }
        if showLevels, coordinator.sneakPeek.show, coordinator.sneakPeek.type.isLevel { return .level }
        guard let notice = notices.current, !isWaiting else { return nil }
        return .notice(notice)
    }

    private var isWaiting: Bool { hasBar && isBarOpen && shown == nil && notices.current != nil }

    var body: some View {
        ZStack(alignment: .top) {
            if hasBar { morph } else { drop }
        }
        .task {
            try? await Task.sleep(for: .seconds(NoticeStyle.settling))
            isSettled = true
        }
        .onChange(of: target?.id) { hasBar ? become(target) : () }
        .onChange(of: isWaiting) { notices.isHeld = isWaiting }
        .onDisappear { if notices.isHeld { notices.isHeld = false } }
    }

    // MARK: Onglets en bas

    private var morph: some View {
        BarMorph(progress: progress, barSize: barSize, noticeSize: noticeSize) { isMorphing in
            GlassTabBar(
                modules: modules, progress: vm.pager, selection: $coordinator.currentView, drawsGlass: !isMorphing,
                onOpenChange: { isBarOpen = $0 })
                .onGeometryChange(for: CGSize.self) { $0.size } action: { barSize = $0 }
        } notice: {
            if let shown {
                content(shown).id(shown.id).transition(.opacity)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { resize(to: $0) }
                    .onHover { hold($0) }
            }
        }
        .padding(.top, GlassTabBar.gap)
        // Presque transparent : la souris traverse l'écart sans fermer l'encoche.
        .background(Color.black.opacity(0.01))
    }

    private func become(_ target: UnderNotice?) {
        guard let target else {
            return withAnimation(reduceMotion ? nil : .linear(duration: DropMotion.departure(isShort: shown == .level))) {
                progress = 0
            } completion: {
                // Une autre annonce a pu arriver pendant le retour.
                guard self.target == nil else { return }
                shown = nil
                noticeSize = .zero
            }
        }
        withAnimation(progress == 0 ? nil : .easeOut(duration: 0.2)) { shown = target }
        withAnimation(reduceMotion ? nil : .linear(duration: DropMotion.arrival(isShort: target == .level))) { progress = 1 }
    }

    /// La première mesure est prise telle quelle ; ensuite (titre plus long, autre annonce) la bulle s'adapte.
    private func resize(to size: CGSize) {
        withAnimation(noticeSize == .zero || reduceMotion ? nil : NotchTheme.openAnimation) { noticeSize = size }
    }

    // MARK: Onglets en haut

    private var drop: some View {
        ZStack(alignment: .top) {
            if let target {
                HangingDrop(shape: AnyShape(Capsule()), isShort: target == .level, isInked: !glass.isOn) {
                    content(target).onHover { hold($0) }
                }
                .id(target.id)
            }
        }
    }

    // MARK: Commun

    private func hold(_ isInside: Bool) { notices.isHeld = isInside && notices.current?.hasButtons == true }

    @ViewBuilder
    private func content(_ item: UnderNotice) -> some View {
        switch item {
        case .level: LevelBubble(type: coordinator.sneakPeek.type, value: coordinator.sneakPeek.value)
        case .notice(let notice):
            // Une annonce du même sujet se met à jour sans renaître.
            NoticeBubble(notice: notices.current.flatMap { $0.subject == notice.subject ? $0 : nil } ?? notice)
        }
    }
}

private enum UnderNotice: Equatable {
    case level
    case notice(NotchNotice)

    var id: String {
        switch self {
        case .level: "level"
        case .notice(let notice): "notice.\(notice.subject)"
        }
    }

    static func == (left: Self, right: Self) -> Bool { left.id == right.id }
}

/// La barre qui se contracte, puis s'étale en annonce. Une seule forme de verre pour les deux.
private struct BarMorph<Bar: View, Notice: View>: View, Animatable {
    var progress: Double
    let barSize: CGSize
    var noticeSize: CGSize
    @ViewBuilder let bar: (_ isMorphing: Bool) -> Bar
    @ViewBuilder let notice: () -> Notice

    nonisolated var animatableData: AnimatablePair<Double, CGSize.AnimatableData> {
        get { AnimatablePair(progress, noticeSize.animatableData) }
        set {
            progress = newValue.first
            noticeSize.animatableData = newValue.second
        }
    }

    var body: some View {
        let motion = BarMotion(progress: progress, bar: barSize, notice: noticeSize)
        let isMorphing = progress > 0
        ZStack(alignment: .top) {
            bar(isMorphing)
                .animation(nil) { $0.opacity(motion.barOpacity) }
                .allowsHitTesting(!isMorphing)
                .accessibilityHidden(isMorphing)
            notice()
                .environment(\.hangsFromNotch, true)
                .animation(nil) { $0.scaleEffect(0.9 + 0.1 * motion.noticeOpacity).opacity(motion.noticeOpacity) }
                .allowsHitTesting(progress == 1)
        }
        .background(alignment: .top) {
            if isMorphing {
                NotchGlass(shape: Capsule())
                    .frame(width: motion.size.width, height: motion.size.height)
                    .environment(\.colorScheme, .dark)
                    .transition(.identity)
                    .transaction { $0.animation = nil }
            }
        }
    }
}

/// Le mouvement, sans dessin.
struct BarMotion {
    let size: CGSize
    let barOpacity: Double
    let noticeOpacity: Double

    init(progress: Double, bar: CGSize, notice: CGSize) {
        // La barre se ramasse d'abord sur elle-même, puis s'étale.
        let squeeze = sin(.pi * min(1, max(0, progress / 0.5)))
        let growth = DropMotion.settle((progress - 0.28) / 0.72)
        size = CGSize(
            width: DropMotion.mix(bar.width * (1 - 0.24 * squeeze), notice.width, growth),
            height: DropMotion.mix(bar.height + 6 * squeeze, notice.height, growth))
        barOpacity = 1 - DropMotion.smooth(progress / 0.28)
        noticeOpacity = DropMotion.contentOpacity(progress)
    }
}
