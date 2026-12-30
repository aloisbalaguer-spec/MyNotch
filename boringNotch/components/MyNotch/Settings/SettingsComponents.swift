//
//  SettingsComponents.swift
//  MyNotch
//
//  Les briques des pages de réglages.
//

import Defaults
import SwiftUI

enum SettingsStyle {
    static let background = Color(rgb: 0x121317)
    static let card = Color(rgb: 0x1C1D23)
    static let line = Color.white.opacity(0.10)
    static let rowHeight: CGFloat = 56
    static let columnWidth: CGFloat = 820
}

private struct SettingsHeaderHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// Ce que l'aperçu, une fois réduit, cache en haut d'une page.
    var settingsHeaderHeight: CGFloat {
        get { self[SettingsHeaderHeightKey.self] }
        set { self[SettingsHeaderHeightKey.self] = newValue }
    }
}

// MARK: - Cartes

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            // Le trait de la dernière ligne passe sous le bord.
            .padding(.bottom, -1)
            .scaledPadding(.horizontal, 18)
            .background(SettingsStyle.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
    }
}

/// Les réglages rares, repliés au départ.
struct MoreOptions<Content: View>: View {
    let count: Int
    @ViewBuilder let content: () -> Content

    @Environment(SettingsMotion.self) private var motion: SettingsMotion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isExpanded = motion?.isExpanded ?? true
        SettingsCard {
            Button {
                withAnimation(reduceMotion ? nil : .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.42)) {
                    motion?.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text("More options").scaledFont(TextSize.title, weight: .semibold)
                    Text(verbatim: "\(count)").scaledFont(TextSize.body, isMonospaced: true).foregroundStyle(NotchTheme.secondary)
                    Spacer()
                    Image(systemName: "chevron.down").scaledFont(TextSize.body, weight: .bold)
                        .foregroundStyle(NotchTheme.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .scaledFrame(height: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(isExpanded ? "Expanded" : "Collapsed"))
            if isExpanded {
                VStack(spacing: 0) { content() }
                    .overlay(alignment: .top) { SettingsStyle.line.frame(height: 1) }
                    .transition(.opacity)
            }
        }
    }
}

/// Éclaire la ligne trouvée par la recherche et donne sa place à la page.
private struct SearchTarget: ViewModifier {
    let title: LocalizedStringKey
    @Environment(SettingsMotion.self) private var motion: SettingsMotion?
    @Environment(\.settingsHeaderHeight) private var headerHeight

    func body(content: Content) -> some View {
        content.background {
            if let motion, motion.target == title {
                let turn = motion.targetTurn
                RoundedRectangle(cornerRadius: Radius.block, style: .continuous).fill(.tint.opacity(0.2))
                    .padding(.horizontal, -10).scaledPadding(.vertical, 3)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(SettingsView.pageSpace)).midY } action: {
                        motion.targetMoved(to: $0, header: headerHeight, turn: turn)
                    }
                    .id(turn)
                    .transition(.opacity)
            }
        }
    }
}

// MARK: - Lignes

private struct RowAppear: ViewModifier {
    @Default(.settingsRowAppear) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isOn = isEnabled && !reduceMotion
        // Lié à la position, jamais à une minuterie : une ligne entrée n'est jamais vide.
        content.scrollTransition(.interactive, axis: .vertical) { view, phase in
            let isEntering = isOn && phase == .bottomTrailing
            return view.opacity(isEntering ? 0.1 : 1).offset(y: isEntering ? 18 : 0)
        }
    }
}

struct SettingsRow<Control: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    /// En fenêtre étroite, le contrôle passe sous le titre.
    var wraps = false
    @ViewBuilder let control: () -> Control

    @Environment(\.isSettingsNarrow) private var isNarrow

    var body: some View {
        let isStacked = wraps && isNarrow
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9)) : AnyLayout(HStackLayout(spacing: 20))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).scaledFont(TextSize.title, weight: .medium)
                if let detail {
                    Text(detail).scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !isStacked { Spacer(minLength: 0) }
            control()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaledPadding(.vertical, 11)
        .scaledFrame(minHeight: SettingsStyle.rowHeight)
        .overlay(alignment: .bottom) { SettingsStyle.line.frame(height: 1) }
        .modifier(SearchTarget(title: title))
        .modifier(RowAppear())
    }
}

struct SettingsTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .scaledFont(TextSize.body, weight: .semibold)
            .foregroundStyle(NotchTheme.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaledPadding(.top, 24)
            .scaledPadding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
            .modifier(SearchTarget(title: text))
            .modifier(RowAppear())
    }
}

struct SettingsSwitch: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).scaledControl()
        }
    }
}

/// Interrupteur relié à un réglage : se redessine quand le réglage change ailleurs (profil, encoche).
struct SettingsToggle: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey?
    @Default private var isOn: Bool

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, key: Defaults.Key<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = Default(key)
    }

    var body: some View { SettingsSwitch(title: title, detail: detail, isOn: $isOn) }
}

struct SettingsMenu<Value: Hashable, Options: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var selection: Value
    @ViewBuilder let options: () -> Options

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            Picker(title, selection: $selection, content: options)
                .labelsHidden().pickerStyle(.menu).scaledControl()
        }
    }
}

struct SettingsSlider: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let step: CGFloat
    let valueText: String

    var body: some View {
        SettingsRow(title: title, detail: detail) {
            HStack(spacing: 12) {
                Slider(value: $value, in: range, step: step) { Text(title) }
                    .labelsHidden().frame(width: 180).scaledControl()
                Text(valueText)
                    .scaledFont(TextSize.body, isMonospaced: true)
                    .foregroundStyle(NotchTheme.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
        }
    }
}

struct SettingsBadge: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .scaledFont(TextSize.body, weight: .semibold)
            .foregroundStyle(NotchTheme.secondary)
            .scaledPadding(.horizontal, 11).scaledPadding(.vertical, 5)
            .background(Capsule().fill(NotchTheme.tile))
    }
}

// MARK: - Segment à pastille glissante

struct SegmentOption<ID: Hashable> {
    let id: ID
    let label: LocalizedStringKey

    init(_ id: ID, _ label: LocalizedStringKey) {
        self.id = id
        self.label = label
    }
}

/// `progress` : la pastille suit un défilement ; sinon elle glisse vers la sélection.
struct SlidingSegment<ID: Hashable>: View {
    let items: [SegmentOption<ID>]
    let selection: ID?
    var progress: PagerProgress?
    let onSelect: (ID) -> Void

    @State private var frames: [ID: CGRect] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let space = "segment"

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.id) { item in
                Button { onSelect(item.id) } label: {
                    label(item.label).foregroundStyle(NotchTheme.secondary).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.id == selection ? .isSelected : [])
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: {
                    frames[item.id] = $0
                }
            }
        }
        .overlay(alignment: .topLeading) {
            SegmentPill(frames: items.compactMap { frames[$0.id] }, index: index, progress: progress) {
                HStack(spacing: 2) {
                    ForEach(items, id: \.id) { label($0.label).foregroundStyle(NotchTheme.onAccent) }
                }
                .fixedSize()
            }
            .animation(
                progress == nil && !reduceMotion ? .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.3) : nil,
                value: selection
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .coordinateSpace(name: space)
        .padding(3)
        .background(Capsule().fill(NotchTheme.tile))
        .fixedSize()
    }

    private var index: Int? { items.firstIndex { $0.id == selection } }

    private func label(_ text: LocalizedStringKey) -> some View {
        Text(text).scaledFont(TextSize.body, weight: .semibold)
            .scaledPadding(.horizontal, 13).scaledPadding(.vertical, 6).fixedSize()
    }
}

private struct SegmentPill<Labels: View>: View {
    let frames: [CGRect]
    let index: Int?
    let progress: PagerProgress?
    let labels: Labels

    init(frames: [CGRect], index: Int?, progress: PagerProgress?, @ViewBuilder labels: () -> Labels) {
        self.frames = frames
        self.index = index
        self.progress = progress
        self.labels = labels()
    }

    var body: some View {
        if let position = progress?.value ?? index.map(CGFloat.init), !frames.isEmpty {
            let rect = PillGeometry.rect(at: position, in: frames)
            let pill = Capsule().frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
            ZStack(alignment: .topLeading) {
                pill.foregroundStyle(.tint)
                labels.mask(alignment: .topLeading) { pill }
            }
        }
    }
}

extension SettingsRow where Control == AnyView {
    /// Ligne avec un segment relié à un réglage à choix.
    init<Option: Hashable & Identifiable & CaseIterable>(
        _ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, selection: Binding<Option>,
        label: @escaping (Option) -> LocalizedStringKey
    ) {
        self.init(title: title, detail: detail) {
            AnyView(
                SlidingSegment(
                    items: Option.allCases.map { SegmentOption($0, label($0)) }, selection: selection.wrappedValue
                ) { selection.wrappedValue = $0 })
        }
    }
}

// MARK: - Pastilles à cocher

struct SettingsChip: View {
    let title: Text
    var icon: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).scaledFont(TextSize.caption, weight: .semibold) }
                title.scaledFont(TextSize.body, weight: .semibold).lineLimit(1)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(NotchTheme.secondary))
            .scaledPadding(.horizontal, 11)
            .scaledFrame(minHeight: 28)
            .background(Capsule().fill(.tint.opacity(isOn ? 0.18 : 0)))
            .background(Capsule().fill(isOn ? .clear : NotchTheme.tile))
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
        .animation(.easeOut(duration: 0.18), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct SettingsToggleChip: View {
    let title: LocalizedStringKey
    @Default private var isOn: Bool

    init(_ title: LocalizedStringKey, key: Defaults.Key<Bool>) {
        self.title = title
        _isOn = Default(key)
    }

    var body: some View { SettingsChip(title: Text(title), isOn: isOn) { isOn.toggle() } }
}

struct ChipFlow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @Environment(\.settingsScale) private var scale
    @Environment(\.isSettingsNarrow) private var isNarrow

    var body: some View { FlowLayout(spacing: 6 * scale, isLeading: isNarrow) { content() } }
}

/// Va à la ligne, aligné à droite, ou à gauche sous un titre.
private struct FlowLayout: Layout {
    let spacing: CGFloat
    let isLeading: Bool

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [[(LayoutSubview, CGSize)]] {
        var lines: [[(LayoutSubview, CGSize)]] = [[]]
        var used: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if used > 0, used + spacing + size.width > width {
                lines.append([])
                used = 0
            }
            used += (used > 0 ? spacing : 0) + size.width
            lines[lines.count - 1].append((subview, size))
        }
        return lines
    }

    private func size(_ line: [(LayoutSubview, CGSize)]) -> CGSize {
        CGSize(
            width: line.reduce(0) { $0 + $1.1.width } + spacing * CGFloat(max(0, line.count - 1)),
            height: line.map(\.1.height).max() ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = lines(proposal.width ?? .infinity, subviews).map(size)
        return CGSize(
            width: sizes.map(\.width).max() ?? 0,
            height: sizes.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, sizes.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            let lineSize = size(line)
            var x = isLeading ? bounds.minX : bounds.maxX - lineSize.width
            for (subview, size) in line {
                subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += lineSize.height + spacing
        }
    }
}

// MARK: - Couleurs

struct AccentDots: View {
    /// nil = suivre l'accent (proposé seulement si `allowsInherit`).
    let selection: NotchAccent?
    var allowsInherit = false
    let onSelect: (NotchAccent?) -> Void

    var body: some View {
        HStack(spacing: 10) {
            if allowsInherit {
                dot(
                    AngularGradient(
                        colors: NotchAccent.allCases.map(\.color) + [NotchAccent.glacier.color],
                        center: .center),
                    isOn: selection == nil, label: "Same as accent"
                ) { onSelect(nil) }
            }
            ForEach(NotchAccent.allCases) { accent in
                dot(accent.color, isOn: selection == accent, label: accent.label) { onSelect(accent) }
            }
        }
    }

    private func dot(
        _ fill: some ShapeStyle, isOn: Bool, label: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Circle().fill(fill).scaledFrame(width: 20, height: 20)
                .scaledPadding(.all, 4)
                .overlay { Circle().strokeBorder(isOn ? NotchTheme.text : .clear, lineWidth: 2) }
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .help(Text(label))
    }
}

struct ModuleBadge: View {
    let module: NotchViews
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        Image(systemName: module.icon)
            .scaledFont(TextSize.title, weight: .semibold)
            .foregroundStyle(module.accent)
            .scaledFrame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: Radius.small).fill(module.accent.opacity(0.15)))
            .accessibilityHidden(true)
    }
}

struct PageBadge: View {
    let icon: String

    var body: some View {
        Image(systemName: icon)
            .scaledFont(TextSize.title, weight: .semibold)
            .foregroundStyle(.tint)
            .scaledFrame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: Radius.small).fill(.tint.opacity(0.15)))
            .accessibilityHidden(true)
    }
}
