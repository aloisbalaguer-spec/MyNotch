//
//  ShelfItemView.swift
//  boringNotch
//
//  Created by Alexander on 2025-09-24.
//

import Defaults
import SwiftUI
import AppKit

struct ShelfView: View {
    @EnvironmentObject var vm: BoringViewModel
    @StateObject var tvm = ShelfStateViewModel.shared
    @StateObject var selection = ShelfSelectionModel.shared
    @StateObject private var quickLookService = QuickLookService()
    @Environment(\.notchAccent) private var accent
    private let spacing: CGFloat = 8
    @Default(.shelfLayout) private var layout
    @Default(.showShelfDropZone) private var showDropZone
    @Default(.showShelfShare) private var showShare
    private let gap: CGFloat = 14
    private let listWidth: CGFloat = 240
    private let shareWidth: CGFloat = 96
    private let minimumDropWidth: CGFloat = 110
    private let itemWidth: CGFloat = 115

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: gap) {
                if !tvm.isEmpty {
                    items.frame(width: itemsWidth(in: geo.size.width))
                }
                // Vide, l'étagère montre toujours où déposer ; sinon c'est au choix.
                if showDropZone || tvm.isEmpty { dropZone } else { Spacer(minLength: 0) }
                if showShare {
                    FileShareView()
                        .frame(width: shareWidth)
                        .environmentObject(vm)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { ShelfStateViewModel.shared.cleanupInvalidItems() }
        // Bind Quick Look to shelf selection
        .onChange(of: selection.selectedIDs) {
            updateQuickLookSelection()
        }
        .quickLookPresenter(using: quickLookService)
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !selection.isDragging else { return false }
        vm.dropEvent = true
        ShelfStateViewModel.shared.load(providers)
        return true
    }
    
    private func updateQuickLookSelection() {
        guard quickLookService.isQuickLookOpen && !selection.selectedIDs.isEmpty else { return }
        
        let selectedItems = selection.selectedItems(in: tvm.items)
        let urls: [URL] = selectedItems.compactMap { item in
            if let fileURL = item.fileURL {
                return fileURL
            }
            if case .link(let url) = item.kind {
                return url
            }
            return nil
        }
        
        if !urls.isEmpty {
            quickLookService.updateSelection(urls: urls)
        }
    }

    /// Les fichiers prennent la place dont ils ont besoin, sans écraser la zone de dépôt.
    private func itemsWidth(in total: CGFloat) -> CGFloat {
        if layout == .list { return listWidth }
        let count = CGFloat(tvm.items.count)
        let wanted = count * itemWidth + max(0, count - 1) * spacing
        let reserved = (showShare ? shareWidth + gap : 0) + (showDropZone ? minimumDropWidth : 0) + gap
        return min(wanted, max(itemWidth, total - reserved))
    }

    private var dropZone: some View {
        RoundedRectangle(cornerRadius: 14)
            .strokeBorder(
                vm.dragDetectorTargeting ? accent : NotchTheme.track,
                style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
            )
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(vm.dragDetectorTargeting ? accent.opacity(0.12) : .clear)
            )
            .overlay {
                Text("Drop files here")
                    .font(.system(size: 13))
                    .foregroundStyle(vm.dragDetectorTargeting ? accent : NotchTheme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(8)
            }
            .frame(height: 104)
            .animation(.easeOut(duration: 0.18), value: vm.dragDetectorTargeting)
            .contentShape(Rectangle())
            .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
                handleDrop(providers: providers)
            }
            .onTapGesture { selection.clear() }
    }

    private var itemViews: some View {
        ForEach(tvm.items) { item in
            ShelfItemView(item: item, isRow: layout == .list)
                .environmentObject(quickLookService)
        }
    }

    private var items: some View {
        Group {
            if layout == .list {
                ScrollView(.vertical) {
                    VStack(spacing: 2) { itemViews }
                }
                .scrollBounceBehavior(.basedOnSize)
                // Faire défiler la liste ne doit pas fermer l'encoche.
                .onHover { vm.isHoveringCalendar = $0 }
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: spacing) { itemViews }.frame(maxHeight: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            }
        }
        .scrollIndicators(.never)
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            handleDrop(providers: providers)
        }
    }
}
