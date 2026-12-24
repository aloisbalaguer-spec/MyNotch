//
//  NotchPager.swift
//  MyNotch
//
//  Les onglets côte à côte dans un défilement horizontal natif, comme dans MyMoney :
//  macOS gère le suivi des doigts, l'élan et le sens de défilement du trackpad.
//

import SwiftUI

/// Position réelle du défilement, en nombre d'onglets (1,5 = entre le 2e et le 3e).
/// À part des vues : pendant un geste, seule la pastille se redessine, pas les pages.
@MainActor
@Observable
final class PagerProgress {
    private(set) var value: CGFloat = 0
    /// Onglet le plus proche ; ne change qu'au passage de la moitié.
    private(set) var nearest = 0

    func update(_ newValue: CGFloat) {
        guard newValue.isFinite, newValue != value else { return }
        value = newValue
        let rounded = Int(newValue.rounded())
        if rounded != nearest { nearest = rounded }
    }
}

struct NotchPager<Page: View>: View {
    @Binding var selection: NotchViews
    let modules: [NotchViews]
    let progress: PagerProgress
    let isSwipeEnabled: Bool
    @ViewBuilder let page: (NotchViews) -> Page

    @State private var position: NotchViews?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        selection: Binding<NotchViews>, modules: [NotchViews], progress: PagerProgress,
        isSwipeEnabled: Bool, @ViewBuilder page: @escaping (NotchViews) -> Page
    ) {
        _selection = selection
        self.modules = modules
        self.progress = progress
        self.isSwipeEnabled = isSwipeEnabled
        self.page = page
        _position = State(initialValue: selection.wrappedValue)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(modules) { module in
                        page(module)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .accessibilityHidden(module != selection)
                            .id(module)
                    }
                }
                .scrollTargetLayout()
                .onGeometryChange(for: CGFloat.self) { content in
                    -content.frame(in: .scrollView(axis: .horizontal)).minX
                } action: { offset in
                    guard geo.size.width > 0 else { return }
                    progress.update(offset / geo.size.width)
                }
            }
            .contentMargins(0, for: .scrollContent)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $position)
            .scrollIndicators(.never)
            .scrollDisabled(!isSwipeEnabled)
        }
        // Balayage terminé : la page affichée devient l'onglet courant.
        .onChange(of: position) { _, newPosition in
            if let newPosition, newPosition != selection { selection = newPosition }
        }
        // Clic, raccourci ou dépôt de fichier : les pages défilent jusqu'à l'onglet.
        .onChange(of: selection) { _, newModule in
            guard position != newModule else { return }
            withAnimation(reduceMotion ? nil : NotchTheme.tabAnimation) { position = newModule }
        }
    }
}
