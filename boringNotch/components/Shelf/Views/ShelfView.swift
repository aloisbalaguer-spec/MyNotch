//
//  ShelfItemView.swift
//  boringNotch
//
//  Created by Alexander on 2025-09-24.
//  Refait pour MyNotch : un carrousel, six actions et quatre destinations pendant le glisser.
//

import AppKit
import Defaults
import SwiftUI

struct ShelfView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var shelf = ShelfStateViewModel.shared
    @ObservedObject private var selection = ShelfSelectionModel.shared
    /// Suit la cible avec un léger retard : passer d'une zone à l'autre ne fait rien clignoter.
    @State private var isReceiving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isReceiving {
                ShelfDestinations().transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if shelf.isEmpty {
                ShelfEmpty().transition(.opacity)
            } else {
                ShelfCarousel().transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isReceiving)
        .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: shelf.isEmpty)
        .task(id: vm.anyDropZoneTargeting && !selection.isDragging) {
            let isTargeted = vm.anyDropZoneTargeting && !selection.isDragging
            if !isTargeted { try? await Task.sleep(for: .milliseconds(250)) }
            if !Task.isCancelled { isReceiving = isTargeted }
        }
        .onAppear { shelf.cleanupInvalidItems() }
    }
}

// MARK: - Vide

private struct ShelfEmpty: View {
    @Environment(\.notchScale) private var scale

    var body: some View {
        HStack(spacing: 26 * scale) {
            ZStack {
                sheet("photo.fill", Color(rgb: 0x6FD3FF)).rotationEffect(.degrees(-14)).offset(x: -34, y: 6)
                sheet("link", Color(rgb: 0xC3A1FF)).rotationEffect(.degrees(13)).offset(x: 34, y: 6)
                sheet("doc.fill", Color(rgb: 0xFF7F78)).offset(y: -4)
            }
            .frame(width: 124, height: 92)
            .scaleEffect(scale)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Nothing on the shelf").font(.system(size: TextSize.title * scale, weight: .bold))
                Text("Drag a file, a link or text to the notch. It waits here without leaving its original place.")
                    .font(.system(size: TextSize.body * scale)).foregroundStyle(NotchTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 290 * scale, alignment: .leading)
        }
    }

    private func sheet(_ icon: String, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: Radius.small).fill(Color(rgb: 0x26272D))
            .overlay(RoundedRectangle(cornerRadius: Radius.small).stroke(.white.opacity(0.14)))
            .overlay(Image(systemName: icon).font(.system(size: TextSize.large)).foregroundStyle(color.opacity(0.8)))
            .frame(width: 52, height: 64)
            .shadow(color: .black.opacity(0.4), radius: 5, y: 3)
    }
}

// MARK: - Carrousel

private struct ShelfCarousel: View {
    @ObservedObject private var shelf = ShelfStateViewModel.shared
    @StateObject private var quickLook = QuickLookService()
    private let actions = ShelfActions.shared
    @State private var currentID: ShelfItem.ID?
    @State private var shareAnchor: NSView?
    @Environment(\.notchScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Le dernier arrivé est au centre tant qu'on n'a rien choisi.
    private var index: Int { shelf.items.firstIndex { $0.id == currentID } ?? max(0, shelf.items.count - 1) }

    var body: some View {
        let current = shelf.items.indices.contains(index) ? shelf.items[index] : nil
        VStack(spacing: 6 * scale) {
            ZStack {
                ForEach(Array(shelf.items.enumerated()), id: \.element.id) { position, item in
                    card(item, offset: position - index)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120 * scale)
            if let current { controls(current) }
        }
        .frame(maxHeight: .infinity)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86), value: index)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86), value: shelf.items.count)
        .onChange(of: shelf.items.map(\.id)) { old, new in
            // Ce qui vient d'arriver se montre.
            if let added = new.last, !old.contains(added) { currentID = added }
        }
        .quickLookPresenter(using: quickLook)
    }

    private func card(_ item: ShelfItem, offset: Int) -> some View {
        let distance = CGFloat(abs(offset)), side: CGFloat = offset < 0 ? -1 : 1
        return ShelfCard(item: item, isCurrent: offset == 0, size: 108 * scale) { currentID = item.id }
            .environmentObject(quickLook)
            .scaleEffect(1 / (1 + distance * 0.13))
            .rotation3DEffect(.degrees(offset == 0 ? 0 : Double(-42 * side)), axis: (0, 1, 0), perspective: 0.55)
            .offset(x: offset == 0 ? 0 : side * (78 + distance * 50) * scale)
            .opacity(distance > 3 ? 0 : 1 - distance * 0.16)
            .zIndex(Double(-abs(offset)))
            .allowsHitTesting(distance <= 3)
            .accessibilityHidden(distance > 3)
    }

    private func controls(_ item: ShelfItem) -> some View {
        let isBusy = actions.isBusy
        return HStack(spacing: 6) {
            step("chevron.left", "Previous", -1)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: item.displayName).font(.system(size: TextSize.body * scale, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle)
                if let problem = actions.problem {
                    Text(problem).foregroundStyle(NotchTheme.negative)
                } else {
                    Text("\(index + 1) of \(shelf.items.count)").foregroundStyle(NotchTheme.secondary)
                }
            }
            .font(.system(size: TextSize.caption * scale).monospacedDigit())
            .lineLimit(1)
            step("chevron.right", "Next", 1)
            Spacer(minLength: 10)
            if isBusy { ProgressView().controlSize(.small).padding(.trailing, 4) }
            ForEach(ShelfAction.allCases) { action in
                ShelfActionButton(action: action, isEnabled: !isBusy && action.accepts(item)) { perform(action, item) }
            }
        }
        .background(ViewAnchor(view: $shareAnchor))
        .frame(height: 34 * scale)
    }

    private func step(_ icon: String, _ label: LocalizedStringKey, _ value: Int) -> some View {
        let isPossible = shelf.items.indices.contains(index + value)
        return NotchIconButton(icon: icon, label: label, diameter: 26 * scale, iconSize: TextSize.caption * scale) {
            currentID = shelf.items[index + value].id
        }
        .disabled(!isPossible)
        .opacity(isPossible ? 1 : 0.25)
    }

    private func perform(_ action: ShelfAction, _ item: ShelfItem) {
        actions.problem = nil
        switch action {
        case .preview:
            if let url = item.URL { quickLook.show(urls: [url], selectFirst: true) }
        case .share: Task { await actions.share([item], from: shareAnchor) }
        case .zip: Task { await actions.make(.zip, from: [item]) }
        case .pdf: Task { await actions.make(.pdf, from: [item]) }
        case .cutout: Task { await actions.make(.cutout, from: [item]) }
        case .remove:
            let next = shelf.items.indices.contains(index + 1) ? index + 1 : index - 1
            currentID = shelf.items.indices.contains(next) ? shelf.items[next].id : nil
            shelf.remove(item)
        }
    }
}

private struct ShelfActionButton: View {
    let action: ShelfAction
    let isEnabled: Bool
    let perform: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var scale

    var body: some View {
        Button(action: perform) {
            Image(systemName: action.icon)
                .font(.system(size: TextSize.body * scale, weight: .semibold))
                .foregroundStyle(isHovering ? NotchTheme.onAccent : NotchTheme.text)
                .frame(width: 32 * scale, height: 32 * scale)
                .background(Circle().fill(isHovering ? action.color : .white.opacity(0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .onHover { isHovering = $0 && isEnabled }
        .animation(.easeOut(duration: 0.16), value: isHovering)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.3)
        .accessibilityLabel(Text(action.label))
        .help(Text(action.label))
    }
}

/// Un aperçu : celui du centre se glisse vers une autre app, les autres viennent au centre.
private struct ShelfCard: View {
    let item: ShelfItem
    let isCurrent: Bool
    let size: CGFloat
    let onSelect: () -> Void
    @StateObject private var model: ShelfItemViewModel
    @EnvironmentObject private var quickLook: QuickLookService
    @State private var thumbnail: NSImage?
    @State private var dragPreview: NSImage?

    init(item: ShelfItem, isCurrent: Bool, size: CGFloat, onSelect: @escaping () -> Void) {
        self.item = item
        self.isCurrent = isCurrent
        self.size = size
        self.onSelect = onSelect
        _model = StateObject(wrappedValue: ShelfItemViewModel(item: item))
    }

    var body: some View {
        Image(nsImage: thumbnail ?? item.icon)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.small))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.45), radius: 9, y: 6)
            .overlay {
                if isCurrent {
                    DraggableClickHandler(
                        item: item, viewModel: model, cachedPreviewImage: $dragPreview,
                        dragPreviewContent: { preview }, onRightClick: model.handleRightClick,
                        onClick: { model.handleClick(event: $0, view: $1) })
                } else {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: onSelect)
                }
            }
            .task {
                model.onQuickLookRequest = { quickLook.show(urls: $0, selectFirst: true) }
                if let url = item.fileURL {
                    thumbnail = await ThumbnailService.shared.thumbnail(for: url, size: CGSize(width: 216, height: 216))
                }
                let renderer = ImageRenderer(content: preview)
                renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
                dragPreview = renderer.nsImage
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: item.displayName))
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onSelect() }
    }

    private var preview: some View {
        DragPreviewView(thumbnail: thumbnail ?? item.icon, displayName: item.displayName)
    }
}

// MARK: - Destinations

/// Pendant le glisser : quatre grandes zones, on lâche directement sur ce qu'on veut faire.
private struct ShelfDestinations: View {
    @State private var target: ShelfDestination?
    @State private var shareAnchor: NSView?
    @State private var hasOnlyImages = DraggedFiles.areAllImages

    var body: some View {
        GeometryReader { geo in
            let unit = (geo.size.width - 30) / 4.35
            HStack(spacing: 10) {
                ForEach(ShelfDestination.allCases) { destination in
                    zone(destination).frame(width: unit * (destination == .keep ? 1.35 : 1))
                }
            }
        }
        .padding(.vertical, 6)
        .background(ViewAnchor(view: $shareAnchor))
        .onAppear { hasOnlyImages = DraggedFiles.areAllImages }
    }

    private func zone(_ destination: ShelfDestination) -> some View {
        let isTargeted = target == destination
        let isPossible = destination != .pdf || hasOnlyImages
        return VStack(spacing: 9) {
            Image(systemName: destination.icon).font(.system(size: TextSize.display, weight: .medium))
                .foregroundStyle(destination.color)
            Text(destination.label).font(.system(size: TextSize.title, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Radius.tile)
                .fill(isTargeted ? AnyShapeStyle(destination.color.opacity(0.3)) : AnyShapeStyle(Color(rgb: 0x191A1F))))
        .overlay(RoundedRectangle(cornerRadius: Radius.tile).strokeBorder(isTargeted ? destination.color : .clear, lineWidth: 2))
        .scaleEffect(isTargeted ? 1.03 : 1)
        .opacity(isPossible ? 1 : 0.35)
        .animation(.easeOut(duration: 0.18), value: isTargeted)
        .contentShape(Rectangle())
        .modifier(DestinationDrop(destination: destination, isPossible: isPossible, target: $target, anchor: shareAnchor))
    }
}

private struct DestinationDrop: ViewModifier {
    let destination: ShelfDestination
    let isPossible: Bool
    @Binding var target: ShelfDestination?
    let anchor: NSView?
    @EnvironmentObject private var vm: BoringViewModel

    func body(content: Content) -> some View {
        if isPossible {
            content
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: isTargeted) { providers in
                    vm.dropEvent = true
                    Task { await ShelfActions.shared.receive(providers, for: destination, from: anchor) }
                    return true
                }
        } else {
            content
        }
    }

    private var isTargeted: Binding<Bool> {
        Binding(
            get: { target == destination },
            set: { isOver in
                if isOver { target = destination } else if target == destination { target = nil }
                vm.dropZoneTargeting = target != nil
            })
    }
}

/// Donne au menu de partage un endroit où s'accrocher.
struct ViewAnchor: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        let anchor = NSView(frame: .zero)
        Task { @MainActor in view = anchor }
        return anchor
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Encoche fermée

/// Trois aperçus en éventail et le nombre de fichiers gardés.
struct ShelfSlot: View {
    let count: Int
    @ObservedObject private var shelf = ShelfStateViewModel.shared

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                ForEach(Array(shelf.items.suffix(3).enumerated()), id: \.element.id) { index, item in
                    MiniThumbnail(item: item)
                        .rotationEffect(.degrees(Double(index * 11 - 7)))
                        .offset(x: CGFloat(index - 1) * 6)
                }
                if shelf.isEmpty { Image(systemName: "tray.fill").font(.system(size: TextSize.body)) }
            }
            .frame(width: 34)
            Text(verbatim: "\(count)").font(.system(size: TextSize.body, weight: .semibold).monospacedDigit())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(count) on the shelf"))
    }
}

private struct MiniThumbnail: View {
    let item: ShelfItem
    @State private var image: NSImage?

    var body: some View {
        Image(nsImage: image ?? item.icon).resizable().aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.tiny))
            .frame(width: 21, height: 21)
            .shadow(color: .black.opacity(0.6), radius: 1.5)
            .task {
                guard let url = item.fileURL else { return }
                image = await ThumbnailService.shared.thumbnail(for: url, size: CGSize(width: 56, height: 56))
            }
    }
}
