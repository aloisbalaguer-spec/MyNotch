//
//  PaneBackdrops.swift
//  MyNotch
//
//  Le fond de certains onglets : la pochette derrière la musique, le ciel derrière la météo.
//  Il suit le glissement entre les pages et se fond en noir vers l'encoche physique, ou teinte le verre.
//

import SwiftUI

struct PaneBackdrops: View {
    let modules: [NotchViews]
    let progress: PagerProgress
    private var glass = OpenNotchGlass()

    var body: some View {
        Group {
            if glass.isOn { decors.mask { GlassMelt.decor } } else { decors.overlay { Self.fade } }
        }
        .overlay { layer(.mac) { MacBackdrop(isActive: $0) } }
        .overlay { layer(.finance) { _ in FinanceBackdrop() } }
        .overlay { AppWave() }
        .allowsHitTesting(false)
    }

    private var decors: some View {
        ZStack {
            // Donne sa taille au fond même quand aucune page n'a de décor.
            Color.clear
            layer(.music) { _ in MusicBackdrop() }
            layer(.weather) { WeatherBackdrop(isActive: $0) }
        }
    }

    /// Du noir pur, sous l'encoche, à la couleur tout en bas. La courbe est plate aux deux bouts :
    /// aucune limite ne se voit.
    private static let fade = LinearGradient(
        stops: (0...24).map { step in
            let t = Double(step) / 24
            let eased = t * t * t * (t * (6 * t - 15) + 10)
            return .init(color: .black.opacity(1 - eased), location: 0.04 + 0.96 * t)
        }, startPoint: .top, endPoint: .bottom)

    @ViewBuilder
    private func layer(_ module: NotchViews, @ViewBuilder content: (Bool) -> some View) -> some View {
        if let index = modules.firstIndex(of: module) {
            let visibility = max(0, 1 - abs(progress.value - CGFloat(index)))
            if visibility > 0 { content(visibility > 0.5).opacity(visibility) }
        }
    }
}
