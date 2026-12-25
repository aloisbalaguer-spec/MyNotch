//
//  PaneBackdrops.swift
//  MyNotch
//
//  Le fond de certains onglets : la pochette derrière la musique, le ciel derrière la météo.
//  Il suit le glissement entre les pages et se fond en noir vers l'encoche physique.
//

import SwiftUI

struct PaneBackdrops: View {
    let modules: [NotchViews]
    let progress: PagerProgress
    let headerHeight: CGFloat

    var body: some View {
        ZStack {
            layer(.music) { _ in MusicBackdrop() }
            layer(.weather) { WeatherBackdrop(isActive: $0) }
        }
        .overlay(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0), .init(color: .black.opacity(0.75), location: 0.45),
                    .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            .frame(height: headerHeight + 26)
        }
        .overlay { AppWave() }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func layer(_ module: NotchViews, @ViewBuilder content: (Bool) -> some View) -> some View {
        if let index = modules.firstIndex(of: module) {
            let visibility = max(0, 1 - abs(progress.value - CGFloat(index)))
            if visibility > 0 { content(visibility > 0.5).opacity(visibility) }
        }
    }
}
