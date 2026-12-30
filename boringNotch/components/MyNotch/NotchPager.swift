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

struct NotchPager<Item: Hashable, Page: View>: View {
    @Binding var selection: Item
    let modules: [Item]
    let progress: PagerProgress
    let isSwipeEnabled: Bool
    @ViewBuilder let page: (Item) -> Page

    @Environment(\.isNotchPreview) private var isPreview
    @State private var position: Item?
    private let start: Item

    /// `start` évite de lire la sélection ici : sinon la vue parente, donc toutes les pages,
    /// serait refaite à chaque changement d'onglet.
    init(
        selection: Binding<Item>, start: Item? = nil, modules: [Item], progress: PagerProgress,
        isSwipeEnabled: Bool, @ViewBuilder page: @escaping (Item) -> Page
    ) {
        _selection = selection
        self.modules = modules
        self.progress = progress
        self.isSwipeEnabled = isSwipeEnabled
        self.page = page
        self.start = start ?? selection.wrappedValue
        _position = State(initialValue: self.start)
    }

    private var startAnchor: UnitPoint {
        guard modules.count > 1, let index = modules.firstIndex(of: start) else { return .topLeading }
        return UnitPoint(x: CGFloat(index) / CGFloat(modules.count - 1), y: 0)
    }

    var body: some View {
        if isPreview {
            // Dans une vue rétrécie, AppKit recale le défilement natif sur un pixel entier à chaque
            // mise en page : les écarts s'additionnent et l'aperçu s'arrête entre deux onglets.
            GeometryReader { geo in
                pages(geo.size).modifier(
                    StillPager(selection: $selection, modules: modules, width: geo.size.width, progress: progress))
            }
        } else {
            scrollingPages
        }
    }

    private func pages(_ size: CGSize) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                page(module)
                    .frame(width: size.width, height: size.height)
                    .modifier(PagerSlot(index: index, progress: progress))
                    .id(module)
            }
        }
    }

    private var scrollingPages: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                pages(geo.size)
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
            // À l'ouverture la largeur n'est pas encore connue : l'ancre donne la bonne page
            // dès la première image, là où la position seule serait perdue.
            .defaultScrollAnchor(startAnchor)
            .scrollIndicators(.never)
            .scrollDisabled(!isSwipeEnabled)
        }
        .background(
            PagerSync(
                selection: $selection, position: $position))
    }
}

/// À part, pour que changer d'onglet ne refasse pas le contenu des pages.
private struct PagerSlot: ViewModifier {
    let index: Int
    let progress: PagerProgress

    func body(content: Content) -> some View {
        content.accessibilityHidden(progress.nearest != index)
    }
}

/// Les pages d'un aperçu, qu'on ne fait pas défiler au doigt.
private struct StillPager<Item: Hashable>: ViewModifier {
    @Binding var selection: Item
    let modules: [Item]
    let width: CGFloat
    let progress: PagerProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let index = modules.firstIndex(of: selection) ?? 0
        content
            .offset(x: -CGFloat(index) * width)
            .animation(reduceMotion ? nil : NotchTheme.tabAnimation, value: index)
            .onChange(of: index, initial: true) { progress.update(CGFloat(index)) }
    }
}

/// Accorde le défilement et l'onglet courant, sans redessiner les pages.
private struct PagerSync<Item: Hashable>: View {
    @Binding var selection: Item
    @Binding var position: Item?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            // Balayage terminé : la page affichée devient l'onglet courant.
            .onChange(of: position) { _, newPosition in
                guard let newPosition, newPosition != selection else { return }
                selection = newPosition
            }
            // Clic, raccourci ou dépôt de fichier : les pages défilent jusqu'à l'onglet.
            .onChange(of: selection) { _, _ in
                guard position != selection else { return }
                withAnimation(reduceMotion ? nil : NotchTheme.tabAnimation) { position = selection }
            }
    }
}
