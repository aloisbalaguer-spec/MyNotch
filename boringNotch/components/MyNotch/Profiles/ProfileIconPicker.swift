//
//  ProfileIconPicker.swift
//  MyNotch
//
//  L'icône d'un profil ; un clic ouvre une bulle où en choisir une autre.
//

import SwiftUI

struct ProfileIcon: Identifiable {
    /// Le nom du symbole d'Apple.
    let id: String
    /// Lu par VoiceOver et affiché au survol.
    let label: LocalizedStringKey

    static let all: [ProfileIcon] = [
        .init(id: "house.fill", label: "House"), .init(id: "book.fill", label: "Book"),
        .init(id: "moon.fill", label: "Moon"), .init(id: "briefcase.fill", label: "Briefcase"),
        .init(id: "gamecontroller.fill", label: "Controller"), .init(id: "dumbbell.fill", label: "Dumbbell"),
        .init(id: "headphones", label: "Headphones"), .init(id: "sun.max.fill", label: "Sun"),
        .init(id: "cup.and.saucer.fill", label: "Coffee"), .init(id: "airplane", label: "Plane"),
        .init(id: "car.fill", label: "Car"), .init(id: "chevron.left.forwardslash.chevron.right", label: "Code"),
        .init(id: "music.note", label: "Music"), .init(id: "figure.run", label: "Runner"),
        .init(id: "graduationcap.fill", label: "Studies"), .init(id: "heart.fill", label: "Heart"),
        .init(id: "bed.double.fill", label: "Bed"), .init(id: "fork.knife", label: "Meal"),
        .init(id: "cart.fill", label: "Shopping"), .init(id: "film.fill", label: "Cinema"),
        .init(id: "paintpalette.fill", label: "Palette"), .init(id: "camera.fill", label: "Photo camera"),
        .init(id: "person.2.fill", label: "Group"), .init(id: "leaf.fill", label: "Leaf"),
    ]
}

struct ProfileIconPicker: View {
    let icon: String
    let onPick: (String) -> Void
    @State private var isOpen = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            Image(systemName: icon)
                .scaledFont(TextSize.title, weight: .semibold)
                .foregroundStyle(.tint)
                .scaledFrame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: Radius.small).fill(.tint.opacity(isOpen ? 0.3 : 0.15)))
                .contentShape(RoundedRectangle(cornerRadius: Radius.small))
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text("Icon"))
        .help(Text("Icon"))
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            ProfileIconGrid(selection: icon) {
                onPick($0)
                isOpen = false
            }
        }
    }
}

struct ProfileIconGrid: View {
    static let columns = 8
    static let cell: CGFloat = 38
    static let gap: CGFloat = 7
    static let inset: CGFloat = 14

    let selection: String
    let onPick: (String) -> Void
    @Environment(\.settingsScale) private var scale

    var body: some View {
        let column = GridItem(.fixed(Self.cell * scale), spacing: Self.gap * scale)
        LazyVGrid(columns: Array(repeating: column, count: Self.columns), spacing: Self.gap * scale) {
            ForEach(ProfileIcon.all) { icon in
                Cell(icon: icon, isSelected: icon.id == selection) { onPick(icon.id) }
            }
        }
        .fixedSize()
        .scaledPadding(.all, Self.inset)
        .preferredColorScheme(.dark)
    }

    private struct Cell: View {
        let icon: ProfileIcon
        let isSelected: Bool
        let action: () -> Void
        @Environment(\.notchAccent) private var accent
        @Environment(\.settingsScale) private var scale
        @State private var isHovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 10 * scale, style: .continuous)
            Button(action: action) {
                Image(systemName: icon.id)
                    .scaledFont(16, weight: .semibold)
                    .foregroundStyle(isSelected ? NotchTheme.onAccent : NotchTheme.text)
                    .scaledFrame(width: ProfileIconGrid.cell, height: ProfileIconGrid.cell)
                    .background(shape.fill(isSelected ? accent : .white.opacity(isHovering ? 0.18 : 0.08)))
                    .contentShape(shape)
            }
            .buttonStyle(NotchPressStyle())
            .onHover { isHovering = $0 }
            .accessibilityLabel(Text(icon.label))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .help(Text(icon.label))
        }
    }
}
