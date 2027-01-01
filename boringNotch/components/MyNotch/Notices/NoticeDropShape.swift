//
//  NoticeDropShape.swift
//  MyNotch
//
//  La naissance d'une annonce : l'encoche gonfle, un filet s'étire puis casse, et la goutte devient la bulle.
//  Le départ rejoue le même film à l'envers.
//

import SwiftUI

/// Le mouvement, sans dessin. Hauteurs comptées depuis le bas de l'encoche.
struct DropMotion {
    /// Une demi-seconde à l'arrivée ; presque deux fois moins pour une commande du clavier.
    static func arrival(isShort: Bool) -> Double { isShort ? 0.29 : 0.5 }
    static func departure(isShort: Bool) -> Double { arrival(isShort: isShort) * 0.75 }

    /// Milieu, largeur et hauteur de la goutte.
    let center: CGFloat
    let size: CGSize
    /// Rayon du filet qui la relie à l'encoche, et arrondi de ses attaches.
    let thread: CGFloat
    let fillet: CGFloat
    /// 0 : filet entier ; 1 : rompu, ses deux bouts résorbés.
    let rupture: CGFloat

    /// `progress` : 0, rien ne dépasse de l'encoche ; 1, la bulle est posée.
    init(progress: Double, final: CGSize, gap: CGFloat) {
        let radius = Self.mix(5, 15, Self.smooth(progress / 0.4))
        let growth = Self.settle((progress - 0.42) / 0.58)
        let stretch = sin(.pi * min(1, max(0, progress / 0.6)))
        center = Self.mix(-5, gap + final.height / 2, Self.smooth(progress / 0.62))
        size = CGSize(
            width: Self.mix(2 * radius * (1 - 0.12 * stretch), final.width, growth),
            height: Self.mix(2 * radius * (1 + 0.28 * stretch), final.height, growth))
        rupture = Self.smooth((progress - 0.47) / 0.22)
        // L'encoche gonfle depuis zéro, elle ne sursaute pas.
        let swelling = Self.smooth(progress / 0.16)
        thread = max(14 * swelling * (1 - Self.smooth((progress - 0.1) / 0.44)), rupture > 0 ? 2.2 * (1 - rupture) : 0)
        fillet = 16 * swelling * (1 - rupture)
    }

    /// Le texte n'apparaît qu'une fois la goutte assez large pour lui.
    static func contentOpacity(_ progress: Double) -> Double { smooth((progress - 0.6) / 0.34) }

    static func smooth(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    /// Rapide puis doux, sans rebond.
    static func settle(_ value: Double) -> Double { 1 - pow(1 - min(1, max(0, value)), 3.2) }

    static func mix(_ from: CGFloat, _ to: CGFloat, _ part: Double) -> CGFloat { from + (to - from) * part }
}

/// Le contour de la goutte et de son filet, dans un cadre qui commence au bas de l'encoche.
struct NoticeDropShape: Shape {
    let progress: Double
    let gap: CGFloat
    /// La forme de la bulle une fois posée.
    let resting: AnyShape

    private static let step: CGFloat = 0.5
    /// La goutte commence un peu derrière l'encoche : aucun jour entre les deux.
    private static let overlap: CGFloat = 2

    func path(in rect: CGRect) -> Path {
        let final = CGSize(width: rect.width, height: rect.height - gap)
        guard progress < 1, final.height > 0 else {
            return resting.path(in: CGRect(x: rect.minX, y: rect.minY + gap, width: rect.width, height: max(0, final.height)))
        }
        return outline(DropMotion(progress: progress, final: final, gap: gap), in: rect)
    }

    /// La forme est symétrique : ligne par ligne, on cherche jusqu'où elle s'étend depuis son milieu.
    private func outline(_ drop: DropMotion, in rect: CGRect) -> Path {
        let field = DropField(drop)
        var path = Path()
        var rows: [CGPoint] = []
        func closePiece() {
            if rows.count > 1 {
                path.addLines(rows.map { CGPoint(x: rect.midX + $0.x, y: rect.minY + $0.y) }
                    + rows.reversed().map { CGPoint(x: rect.midX - $0.x, y: rect.minY + $0.y) })
                path.closeSubpath()
            }
            rows = []
        }
        for y in stride(from: Self.step / 2, through: min(field.bottom, rect.height), by: Self.step) {
            guard field.distance(0, y) <= 0 else { closePiece(); continue }
            var inside: CGFloat = 0, outside = rect.width / 2
            for _ in 0..<10 {
                let middle = (inside + outside) / 2
                if field.distance(middle, y) <= 0 { inside = middle } else { outside = middle }
            }
            if y < Self.step { rows.append(CGPoint(x: inside, y: -Self.overlap)) }
            rows.append(CGPoint(x: inside, y: y))
        }
        closePiece()
        return path
    }
}

/// Distance signée à la goutte, négative dedans. Les surfaces proches fusionnent, comme de l'eau.
private struct DropField {
    private let drop: DropMotion
    private let radius: CGFloat
    /// Là où s'arrête le bout du filet resté à l'encoche, et où commence celui de la goutte.
    private let upperEnd: CGFloat
    private let lowerStart: CGFloat

    init(_ drop: DropMotion) {
        self.drop = drop
        radius = min(drop.size.height / 2, drop.size.width / 2, drop.size.height > 54 ? 24 : .infinity)
        let top = drop.center - drop.size.height / 2
        upperEnd = top / 2 + (-16 - top / 2) * drop.rupture
        lowerStart = top / 2 + (top / 2 + 10) * drop.rupture
    }

    var bottom: CGFloat {
        max(drop.center + drop.size.height / 2, drop.rupture > 0 ? 0 : max(0, drop.center) + drop.thread) + drop.fillet / 4 + 1
    }

    func distance(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let body = bubble(x, y)
        guard drop.rupture < 1 else { return body }
        let isWhole = drop.rupture <= 0
        let upper = thread(x, y, from: -16, to: isWhole ? max(0, drop.center) : upperEnd)
        let lower = isWhole ? upper : thread(x, y, from: lowerStart, to: drop.center)
        return min(melt(y, upper), melt(body, lower))
    }

    private func bubble(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let dx = x - (drop.size.width / 2 - radius), dy = abs(y - drop.center) - (drop.size.height / 2 - radius)
        return hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - radius
    }

    private func thread(_ x: CGFloat, _ y: CGFloat, from: CGFloat, to: CGFloat) -> CGFloat {
        hypot(x, y - min(max(y, min(from, to)), max(from, to))) - drop.thread
    }

    /// Union adoucie de deux surfaces.
    private func melt(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        guard drop.fillet > 0.3 else { return min(a, b) }
        let overlap = max(drop.fillet - abs(a - b), 0) / drop.fillet
        return min(a, b) - overlap * overlap * drop.fillet / 4
    }
}

// MARK: - Vues

private struct HangsFromNotchKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Vrai sous l'encoche fermée : la goutte dessine elle-même le verre de la bulle.
    var hangsFromNotch: Bool {
        get { self[HangsFromNotchKey.self] }
        set { self[HangsFromNotchKey.self] = newValue }
    }
}

/// Le verre d'une bulle immobile (encoche ouverte, aperçu des réglages).
struct RestingGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.hangsFromNotch) private var hangsFromNotch

    func body(content: Content) -> some View {
        content.background { if !hangsFromNotch { NotchGlass(shape: shape) } }
    }
}

/// Une bulle sous l'encoche fermée, écart compris, à un instant de sa naissance.
/// Le verre est dessiné ici et non dans la bulle : une transition ne transmet pas son environnement.
struct WaterDrop: ViewModifier, Animatable {
    var progress: Double
    let resting: AnyShape
    /// Noire à sa naissance, comme l'encoche d'où elle sort ; pas sous une encoche en verre.
    let isInked: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let opacity = DropMotion.contentOpacity(progress)
        let shape = NoticeDropShape(progress: progress, gap: NoticeDrop.gap, resting: resting)
        content
            // Chaque image est déjà calculée : sans cela, l'animation s'appliquerait une seconde fois dedans
            // (texte en retard, ancien verre fondu dans le nouveau).
            .animation(nil) { $0.scaleEffect(0.9 + 0.1 * opacity).opacity(opacity) }
            .background {
                NotchGlass(shape: shape)
                    .overlay { if isInked { ink(shape) } }
                    .environment(\.colorScheme, .dark)
                    .transaction { $0.animation = nil }
            }
    }

    /// Près de l'encoche la goutte est encore noire ; elle s'éclaircit en s'en éloignant.
    private func ink(_ shape: NoticeDropShape) -> some View {
        GeometryReader { geo in
            let drop = DropMotion(
                progress: progress, final: CGSize(width: geo.size.width, height: geo.size.height - NoticeDrop.gap),
                gap: NoticeDrop.gap)
            let end = max(8, (drop.center - drop.size.height / 2) / 2 + 10 + drop.thread) + 6
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .black, location: 0), .init(color: .black.opacity(0.75), location: 0.45),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top, endPoint: UnitPoint(x: 0.5, y: min(1, end / max(1, geo.size.height)))))
                .opacity(1 - drop.rupture)
        }
        .allowsHitTesting(false)
    }
}

/// Une seule transition pour l'aller et le retour : `.asymmetric` poserait les deux gouttes à la fois,
/// donc deux verres, dont un déjà fini derrière celui qui naît.
/// Le rythme est dans `DropMotion` : le temps, lui, avance régulièrement.
struct WaterDropTransition: Transition {
    let resting: AnyShape
    let isShort: Bool
    let isInked: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let duration = phase == .didDisappear
            ? DropMotion.departure(isShort: isShort) : DropMotion.arrival(isShort: isShort)
        content
            .modifier(WaterDrop(progress: phase.isIdentity ? 1 : 0, resting: resting, isInked: isInked))
            .animation(.linear(duration: duration), value: phase)
    }
}

/// Une bulle accrochée sous l'encoche, qui en naît et y retourne en goutte.
struct HangingDrop<Content: View>: View {
    let shape: AnyShape
    let isShort: Bool
    var isInked = true
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let bubble = content().environment(\.hangsFromNotch, true)
            .contentShape(Rectangle())
            .padding(.top, NoticeDrop.gap)
            // Presque transparent : la souris traverse l'écart sans lâcher l'annonce.
            .background(Color.black.opacity(0.01))
        if reduceMotion {
            bubble.modifier(WaterDrop(progress: 1, resting: shape, isInked: isInked)).transition(.opacity)
        } else {
            bubble.transition(WaterDropTransition(resting: shape, isShort: isShort, isInked: isInked))
        }
    }
}
