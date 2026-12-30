//
//  ClipboardPane.swift
//  MyNotch
//
//  Carrousel : la copie choisie au centre, les autres s'inclinent en profondeur.
//

import SwiftUI

struct ClipboardPane: View {
    @EnvironmentObject private var vm: BoringViewModel
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let store = ClipboardStore.shared
    @State private var position: CGFloat = 0
    @State private var dragStart: CGFloat?
    @State private var samples = ClipboardStore.samples(at: Date())

    /// Course des doigts qui passe d'une carte à la suivante.
    private static let step: CGFloat = 105
    private var items: [ClipItem] { isPreview && store.items.isEmpty ? samples : store.items }
    private var last: CGFloat { CGFloat(max(0, items.count - 1)) }

    var body: some View {
        Group {
            if !isPreview, !store.isAllowed {
                NotchEmptyPane(
                    icon: "doc.on.clipboard", message: "To keep your copies, choose “Always allow” for MyNotch",
                    actionTitle: "Allow access", action: store.requestAccess)
            } else if items.isEmpty {
                NotchEmptyPane(
                    icon: "doc.on.clipboard", title: "Copy something",
                    message: "Text, link, image or color. It will line up here by itself.")
            } else {
                carousel
            }
        }
        .undoBanner(store.undo, "Copy deleted")
        .onHover { vm.isHoveringCalendar = $0 }
        .onDisappear { if !isPreview { vm.isHoveringCalendar = false } }
        // Une nouvelle copie vient au centre.
        .onChange(of: items.first?.id) { settle(at: 0) }
        .onChange(of: items.count) { if position > last { settle(at: last) } }
    }

    private var carousel: some View {
        CarouselStage(position: position, items: items, scale: scale, copied: store.copied, onRemove: remove) { index in
            if Int(position.rounded()) == index { store.copy(items[index]) } else { settle(at: CGFloat(index)) }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    let start = dragStart ?? position
                    dragStart = start
                    position = clamped(start - value.translation.width / (Self.step * scale))
                }
                .onEnded { value in
                    let start = dragStart ?? position
                    dragStart = nil
                    settle(at: start - value.predictedEndTranslation.width / (Self.step * scale))
                }
        )
        .background(
            CarouselWheel(
                canMove: { delta in delta > 0 ? position > 0.01 : position < last - 0.01 },
                onMove: { position = clamped(position - $0 / (Self.step * scale)) },
                onEnd: { settle(at: position - $0 / (Self.step * scale)) }))
        .accessibilityElement(children: .contain)
    }

    private func remove(_ item: ClipItem) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { store.remove(item) }
    }

    private func clamped(_ value: CGFloat) -> CGFloat { min(max(value, 0), last) }

    private func settle(at value: CGFloat) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88)) { position = clamped(value.rounded()) }
    }
}

/// Redessinée à chaque image : chaque carte suit sa vraie trajectoire.
private struct CarouselStage: View, Animatable {
    var position: CGFloat
    let items: [ClipItem]
    let scale: CGFloat
    let copied: UUID?
    let onRemove: (ClipItem) -> Void
    let onTap: (Int) -> Void

    var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        ZStack {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let distance = CGFloat(index) - position
                if abs(distance) < 4.6 { card(item, index, distance) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func card(_ item: ClipItem, _ index: Int, _ distance: CGFloat) -> some View {
        let away = abs(distance), near = min(away, 1), far = max(0, away - 1)
        let side: CGFloat = distance < 0 ? -1 : 1
        return Button { onTap(index) } label: {
            ClipCard(item: item, scale: scale, isCopied: copied == item.id)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(item.label) + Text(verbatim: " " + item.text.prefix(80)))
        .accessibilityAction(named: Text("Delete")) { onRemove(item) }
        .overlay(alignment: .topTrailing) { if away < 0.5 { ClipDeleteButton { onRemove(item) } } }
        .brightness(-near * 0.12 - far * 0.05)
        .rotation3DEffect(.degrees(-side * near * 46), axis: (0, 1, 0), perspective: 0.45)
        .scaleEffect(760 / (760 + near * 110 + far * 46))
        .offset(x: side * (near * 134 + far * 62) * scale)
        .opacity(min(1, max(0, 4.6 - away)))
        .zIndex(-away)
    }
}

/// Visible seulement sous la souris, sur la carte du centre.
private struct ClipDeleteButton: View {
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.isNotchPreview) private var isPreview

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: TextSize.caption, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.black.opacity(0.6)))
                .padding(8).contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
        .opacity(isHovering ? 1 : 0.55)
        .onHover { isHovering = $0 }
        .opacity(isPreview ? 0 : 1)
        .accessibilityHidden(true)
        .help(Text("Delete"))
    }
}

struct ClipCard: View {
    let item: ClipItem
    let scale: CGFloat
    var isCopied = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.tile * scale, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            background
            VStack(alignment: .leading, spacing: 4 * scale) {
                content
                Spacer(minLength: 0)
                HStack(spacing: 4 * scale) {
                    Text(item.label)
                    Text(item.date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                }
                .font(.system(size: TextSize.caption * scale, weight: .medium)).opacity(0.72).lineLimit(1)
            }
            .padding(14 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if isCopied {
                Rectangle().fill(NotchTheme.text)
                    .overlay {
                        Label("Copied", systemImage: "checkmark").font(.system(size: TextSize.title * scale, weight: .bold))
                            .foregroundStyle(NotchTheme.onAccent)
                    }
                    .transition(.opacity)
            }
        }
        .foregroundStyle(isLight ? NotchTheme.onAccent : NotchTheme.text)
        .frame(width: 192 * scale, height: 150 * scale)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1)) }
        .contentShape(shape)
        .animation(.easeOut(duration: 0.18), value: isCopied)
    }

    private var isLight: Bool {
        guard case .color(let rgb) = item.kind else { return false }
        let red = Double((rgb >> 16) & 0xFF), green = Double((rgb >> 8) & 0xFF), blue = Double(rgb & 0xFF)
        return 0.299 * red + 0.587 * green + 0.114 * blue > 140
    }

    @ViewBuilder
    private var content: some View {
        let text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch item.kind {
        case .image: EmptyView()
        case .code: Text(verbatim: String(text.prefix(400))).font(.system(size: TextSize.caption * scale, design: .monospaced))
        case .text: Text(verbatim: String(text.prefix(400))).font(.system(size: TextSize.body * scale)).lineSpacing(1)
        case .link:
            Text(verbatim: URL(string: text)?.host()?.replacingOccurrences(of: "www.", with: "") ?? text)
                .font(.system(size: TextSize.title * scale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: URL(string: text)?.path() ?? "").font(.system(size: TextSize.body * scale)).opacity(0.75).lineLimit(3)
        case .address, .phone, .color: Text(verbatim: text).font(.system(size: TextSize.title * scale, weight: .bold))
        }
    }

    @ViewBuilder
    private var background: some View {
        switch item.kind {
        case .text: gradient(0x2A2C35, 0x1D1E24)
        case .link: gradient(0x2B4C86, 0x1C2C52)
        case .code: gradient(0x16202E, 0x0F141C)
        case .address: gradient(0x2F5D4B, 0x1B3530)
        case .phone: gradient(0x4A3F77, 0x2A2547)
        case .color(let rgb): Color(rgb: rgb)
        case .image:
            Color(rgb: 0x1D1E24)
                .overlay { if let preview = item.preview { Image(nsImage: preview).resizable().aspectRatio(contentMode: .fill) } }
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom) }
        }
    }

    private func gradient(_ top: UInt32, _ bottom: UInt32) -> some View {
        LinearGradient(colors: [Color(rgb: top), Color(rgb: bottom)], startPoint: .topLeading, endPoint: .bottom)
    }
}

/// Deux doigts sur le carrousel font défiler les cartes. Arrivé au bout, le geste passe à l'onglet voisin.
private struct CarouselWheel: NSViewRepresentable {
    let canMove: (CGFloat) -> Bool
    let onMove: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    func makeNSView(context: Context) -> WheelView { WheelView() }

    func updateNSView(_ view: WheelView, context: Context) {
        view.canMove = canMove
        view.onMove = onMove
        view.onEnd = onEnd
    }

    final class WheelView: NSView {
        var canMove: (CGFloat) -> Bool = { _ in false }
        var onMove: (CGFloat) -> Void = { _ in }
        var onEnd: (CGFloat) -> Void = { _ in }
        private var monitor: Any?
        /// nil tant que la direction du geste n'est pas connue.
        private var isMine: Bool?
        private var speed: CGFloat = 0

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) == true ? nil : event
            }
        }

        /// Vrai si le geste est pour le carrousel.
        private func handle(_ event: NSEvent) -> Bool {
            if event.phase == .began { isMine = nil }
            // L'élan du trackpad suit le geste : déjà pris en compte à la fin.
            if event.momentumPhase != [] { return isMine == true }
            if isMine == nil {
                guard event.window === window, bounds.contains(convert(event.locationInWindow, from: nil)),
                    abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY), event.phase != []
                else { return false }
                isMine = canMove(event.scrollingDeltaX)
            }
            guard isMine == true else { return false }
            if event.phase == .ended || event.phase == .cancelled {
                onEnd(speed * 6)
                speed = 0
            } else {
                speed = speed * 0.6 + event.scrollingDeltaX * 0.4
                onMove(event.scrollingDeltaX)
            }
            return true
        }
    }
}
