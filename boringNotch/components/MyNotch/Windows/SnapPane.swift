//
//  SnapPane.swift
//  MyNotch
//
//  Dans l'encoche ouverte : les dispositions, puis les fenêtres à mettre dans la zone libre.
//

import Defaults
import SwiftUI

struct SnapPane: View {
    @EnvironmentObject private var vm: BoringViewModel
    private let center = SnapCenter.shared
    @Default(.notchAccent) private var accent

    var body: some View {
        let palette = SnapCenter.palette(for: vm)
        ZStack(alignment: .topLeading) {
            Color.clear
            switch center.step {
            case .choose(let target): layouts(target, palette)
            case .fill(let layout, let zone, let windows): fill(layout, zone, windows, palette).transition(.opacity)
            case .explain: explain(palette)
            case nil: EmptyView()
            }
        }
        .foregroundStyle(NotchTheme.text)
        .environment(\.notchAccent, accent.color)
        .tint(accent.color)
        .onHover { center.isHovered = $0 }
    }

    /// De chaque côté de l'encoche physique.
    private func header(_ left: LocalizedStringKey, _ right: LocalizedStringKey?, _ palette: SnapPalette) -> some View {
        HStack {
            Text(left).accessibilityAddTraits(.isHeader)
            Spacer(minLength: vm.closedNotchSize.width)
            if let right { Text(right).foregroundStyle(accent.color) }
        }
        .font(.system(size: TextSize.body, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        .padding(.horizontal, 18)
        .frame(width: palette.width, height: palette.headerHeight)
    }

    private func layouts(_ target: SnapTarget?, _ palette: SnapPalette) -> some View {
        ZStack(alignment: .topLeading) {
            header("Drop the window on a zone", target?.layout.label, palette)
            ForEach(Array(SnapLayout.allCases.enumerated()), id: \.element) { index, layout in
                let frame = palette.frame(index)
                SnapThumbnail(layout: layout, selected: target?.layout == layout ? target?.zone : nil)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
    }

    private func fill(_ layout: SnapLayout, _ zone: Int, _ windows: [SnapWindow], _ palette: SnapPalette) -> some View {
        VStack(spacing: 0) {
            header("And here?", layout.label, palette)
            HStack(spacing: 14) {
                SnapThumbnail(layout: layout, selected: zone).frame(width: 112, height: 76)
                ForEach(windows) { window in SnapWindowButton(window: window) { center.fill(with: window) } }
            }
            .frame(maxHeight: .infinity)
            NotchCapsuleButton(title: "Nothing") { center.end() }
        }
        .padding(.bottom, 18)
        .frame(width: palette.width, height: vm.notchSize.height)
    }

    private func explain(_ palette: SnapPalette) -> some View {
        NotchEmptyPane(
            icon: "rectangle.split.2x1", title: "Arrange your windows from here",
            message: "macOS asks for the Accessibility permission to let MyNotch move them.",
            actionTitle: "Allow accessibility", action: center.requestAuthorization
        )
        .padding(.top, palette.headerHeight)
        .frame(width: palette.width, height: vm.notchSize.height)
    }
}

struct SnapThumbnail: View {
    let layout: SnapLayout
    let selected: Int?

    var body: some View {
        GeometryReader { geo in
            let area = CGRect(origin: .zero, size: geo.size)
            ForEach(layout.zones.indices, id: \.self) { zone in
                let frame = layout.frame(of: zone, in: area, gap: SnapPalette.zoneGap)
                RoundedRectangle(cornerRadius: Radius.tiny, style: .continuous)
                    .fill(zone == selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.white.opacity(selected == nil ? 0.22 : 0.32)))
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .background(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).fill(.white.opacity(0.08)))
        .animation(.easeOut(duration: 0.12), value: selected)
        .accessibilityElement()
        .accessibilityLabel(Text(layout.label))
    }
}

private struct SnapWindowButton: View {
    let window: SnapWindow
    let action: () -> Void
    @State private var isHovering = false

    private var name: String { window.title.flatMap { $0.isEmpty ? nil : $0 } ?? window.app }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Group {
                    if let icon = window.icon { Image(nsImage: icon).resizable() } else { Image(systemName: "macwindow").resizable().scaledToFit() }
                }
                .frame(width: 44, height: 44)
                Text(verbatim: name).font(.system(size: TextSize.caption, weight: .semibold)).lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(width: 84, height: 88)
            .background(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).fill(.white.opacity(isHovering ? 0.16 : 0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(verbatim: name))
        .help(Text(verbatim: name))
    }
}
