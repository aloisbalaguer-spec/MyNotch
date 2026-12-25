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
    /// Trajet direct vers une page éloignée : la page de départ est posée juste à côté de
    /// l'arrivée, et celles du milieu sont cachées.
    struct Flight: Equatable {
        let from: Int, to: Int
        /// Page dont la place est empruntée par la page de départ.
        var neighbor: Int { to > from ? to - 1 : to + 1 }

        /// La pastille, elle, parcourt toute la distance.
        func position(_ raw: CGFloat) -> CGFloat {
            CGFloat(from) + (raw - CGFloat(neighbor)) * CGFloat(abs(to - from))
        }
    }

    private(set) var value: CGFloat = 0
    /// Onglet le plus proche ; ne change qu'au passage de la moitié.
    private(set) var nearest = 0
    var flight: Flight?

    func update(_ raw: CGFloat) {
        let newValue = flight?.position(raw) ?? raw
        guard newValue.isFinite, newValue != value else { return }
        value = newValue
        var rounded = Int(newValue.rounded())
        if let flight { rounded = abs(newValue - CGFloat(flight.to)) < abs(newValue - CGFloat(flight.from)) ? flight.to : flight.from }
        if rounded != nearest { nearest = rounded }
    }
}

struct NotchPager<Item: Hashable, Page: View>: View {
    @Binding var selection: Item
    let modules: [Item]
    let progress: PagerProgress
    let isSwipeEnabled: Bool
    /// Vrai : un clic sur un onglet éloigné y glisse directement, sans montrer les pages du milieu.
    let skipsMiddle: Bool
    @ViewBuilder let page: (Item) -> Page

    @State private var position: Item?
    @State private var scroller = SoftScroller(axis: .horizontal)
    private let start: Item

    /// `start` évite de lire la sélection ici : sinon la vue parente, donc toutes les pages,
    /// serait refaite à chaque changement d'onglet.
    init(
        selection: Binding<Item>, start: Item? = nil, modules: [Item], progress: PagerProgress,
        isSwipeEnabled: Bool, skipsMiddle: Bool = false, @ViewBuilder page: @escaping (Item) -> Page
    ) {
        _selection = selection
        self.modules = modules
        self.progress = progress
        self.isSwipeEnabled = isSwipeEnabled
        self.skipsMiddle = skipsMiddle
        self.page = page
        self.start = start ?? selection.wrappedValue
        _position = State(initialValue: self.start)
    }

    private var startAnchor: UnitPoint {
        guard modules.count > 1, let index = modules.firstIndex(of: start) else { return .topLeading }
        return UnitPoint(x: CGFloat(index) / CGFloat(modules.count - 1), y: 0)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                        page(module)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .modifier(PagerSlot(index: index, width: geo.size.width, progress: progress))
                            .id(module)
                    }
                }
                .scrollTargetLayout()
                .background(ScrollViewFinder(scroller: scroller))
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
                selection: $selection, position: $position, modules: modules, progress: progress,
                scroller: skipsMiddle ? scroller : nil))
    }
}

/// Place d'une page : à part, pour que changer d'onglet ne refasse pas son contenu.
private struct PagerSlot: ViewModifier {
    let index: Int
    let width: CGFloat
    let progress: PagerProgress

    func body(content: Content) -> some View {
        let flight = progress.flight
        let isMoved = flight?.from == index
        content
            .offset(x: isMoved ? CGFloat((flight?.neighbor ?? index) - index) * width : 0)
            .opacity(flight == nil || isMoved || flight?.to == index ? 1 : 0)
            .accessibilityHidden(progress.nearest != index)
    }
}

/// Accorde le défilement et l'onglet courant, sans redessiner les pages.
private struct PagerSync<Item: Hashable>: View {
    @Binding var selection: Item
    @Binding var position: Item?
    let modules: [Item]
    let progress: PagerProgress
    /// Présent : glissement direct. Absent : défilement de SwiftUI à travers les pages.
    let scroller: SoftScroller?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            // Balayage terminé : la page affichée devient l'onglet courant.
            .onChange(of: position) { _, newPosition in
                guard progress.flight == nil, let newPosition, newPosition != selection else { return }
                selection = newPosition
            }
            // Clic, raccourci ou dépôt de fichier : les pages défilent jusqu'à l'onglet.
            .onChange(of: selection) { _, _ in goToSelection() }
    }

    private func goToSelection() {
        // Pendant un trajet, le clic suivant attend l'arrivée.
        guard progress.flight == nil, position != selection else { return }
        guard !reduceMotion else { return position = selection }
        guard let width = scroller?.scrollView?.contentView.bounds.width, let scroller,
            let to = modules.firstIndex(of: selection), to != progress.nearest,
            modules.indices.contains(progress.nearest)
        else { return withAnimation(NotchTheme.tabAnimation) { position = selection } }

        let flight = PagerProgress.Flight(from: progress.nearest, to: to)
        progress.flight = flight
        // Dans la même image, la page de départ se pose à côté de l'arrivée : rien ne bouge à l'œil.
        if flight.neighbor != flight.from { scroller.jump(to: CGFloat(flight.neighbor) * width) }
        scroller.glide(to: CGFloat(to) * width, duration: NotchTheme.tabDuration) {
            progress.flight = nil
            position = modules[to]
            goToSelection()
        }
    }
}
