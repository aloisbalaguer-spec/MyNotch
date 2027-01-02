//
//  FinancePane.swift
//  MyNotch
//
//  Deux vues de même forme : la cascade du mois, et la courbe du patrimoine. La souris lit chaque part, le grand chiffre suit.
//

import Defaults
import SwiftUI

struct FinancePane: View {
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.financeView) private var firstView
    @State private var hoveredStep: FinanceStep.Kind?
    private let store = FinanceStore.shared

    private var state: FinanceStore.State { isPreview ? .ready(.example()) : store.state }
    private var view: FinanceView { isPreview ? firstView : store.view }

    var body: some View {
        Group {
            switch state {
            case .ready(let summary): content(summary)
            case .unlinked:
                message("Link MyMoney", "Turn on “Afficher dans MyNotch” in MyMoney’s settings.")
            case .unreadable:
                message("Summary unreadable", "Open MyMoney: it will write it again.")
            case .newerFormat:
                NotchEmptyPane(icon: NotchViews.finance.icon, title: "Update MyNotch", message: "MyMoney shares a more recent format.")
            }
        }
        .onAppear { if !isPreview { store.start() } }
        .onDisappear { if !isPreview { store.stop() } }
    }

    private func message(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        NotchEmptyPane(icon: NotchViews.finance.icon, title: title, message: text, actionTitle: "Open MyMoney", action: MoneyApp.open)
    }

    private func content(_ summary: FinanceSummary) -> some View {
        let now = Date()
        return ZStack(alignment: .topTrailing) {
            switch view {
            case .month:
                if let month = summary.month(at: now), !month.isEmpty {
                    monthView(month, summary: summary, now: now)
                } else if summary.month(at: now) == nil {
                    message("This month is missing", "Open MyMoney to refresh it.")
                } else {
                    message("No budget yet", "Add your income and expenses in MyMoney.")
                }
            case .netWorth:
                if summary.netWorth.isEmpty {
                    message("No account yet", "Add your first account in MyMoney.")
                } else {
                    netWorthView(summary)
                }
            }
            pills
        }
    }

    // MARK: Ce mois

    private func monthView(_ month: FinanceSummary.Month, summary: FinanceSummary, now: Date) -> some View {
        let money = FinanceFormat(currency: summary.currency)
        let kind = hoveredStep ?? .left
        return VStack(alignment: .leading, spacing: 0) {
            headline(
                money.text(month.amount(kind)), isNegative: month.amount(kind) < 0,
                detail: detail(kind, month: month, summary: summary, now: now))
            Spacer(minLength: 0)
            FinanceCascade(month: month, money: money, hovered: $hoveredStep)
        }
        .padding(.top, 2 * scale)
        .padding(.horizontal, 6 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func detail(_ kind: FinanceStep.Kind, month: FinanceSummary.Month, summary: FinanceSummary, now: Date) -> Text {
        let name = FinanceDate.monthName(month.month)
        switch kind {
        case .income: return Text("Income in \(name)")
        case .savings:
            let savings = Text("Savings in \(name)")
            guard let next = summary.nextSavings(after: now), let days = FinanceDate.days(from: now, to: next.date) else { return savings }
            return savings + Text(verbatim: ", ") + Text("transfer") + Text(verbatim: " ") + FinanceFormat.moment(days: days, date: next.date)
        case .expenses:
            let count = summary.remaining(at: now)
            return count == 0 ? Text("Expenses in \(name)") : Text("Expenses in \(name), \(count) still to come")
        case .left:
            guard month.left >= 0 else { return Text("Missing to cover your expenses and savings") }
            let left = Text("Left to spend in \(name).")
            guard let next = summary.next(after: now), let days = FinanceDate.days(from: now, to: next.date) else { return left }
            return left + Text(verbatim: " ") + Text(verbatim: next.label).fontWeight(.semibold).foregroundColor(NotchTheme.text)
                + Text(verbatim: " ") + FinanceFormat.moment(days: days, date: next.date)
        }
    }

    // MARK: Patrimoine

    private func netWorthView(_ summary: FinanceSummary) -> some View {
        let points = summary.netWorth
        let index = store.hoveredPoint.flatMap { points.indices.contains($0) ? $0 : nil }
        let shown = points[index ?? points.count - 1]
        return headline(
            FinanceFormat(currency: summary.currency).text(shown.value), isNegative: shown.value < 0,
            detail: index == nil ? trend(summary) : Text("Net worth in \(FinanceDate.monthName(shown.month))")
        )
        .padding(.top, 2 * scale)
        .padding(.horizontal, 6 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { scrubber(count: points.count) }
        .accessibilityElement(children: .combine)
    }

    private func trend(_ summary: FinanceSummary) -> Text {
        guard let change = summary.change else { return Text("Net worth") }
        let isUp = change >= 0
        let ratio = Text(change, format: .percent.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
            .fontWeight(.semibold).foregroundColor(isUp ? NotchTheme.positive : NotchTheme.negative)
        return Text("Net worth") + Text(verbatim: ", ") + ratio + Text(verbatim: " ") + Text("over \(summary.netWorth.count - 1) months")
    }

    /// La courbe est dessinée derrière les pages, d'un bord à l'autre : ici, seulement la souris.
    private func scrubber(count: Int) -> some View {
        GeometryReader { geo in
            Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                guard !isPreview else { return }
                guard case .active(let point) = phase, count > 1, point.y > geo.size.height * 0.42 else {
                    return store.hoveredPoint = nil
                }
                let x = (point.x + FinanceCurve.pageInset) / (geo.size.width + 2 * FinanceCurve.pageInset)
                store.hoveredPoint = min(count - 1, max(0, Int((x * CGFloat(count - 1)).rounded())))
            }
        }
    }

    // MARK: Commun

    private func headline(_ amount: String, isNegative: Bool, detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 1 * scale) {
            Text(verbatim: amount)
                .font(.system(size: TextSize.hero * scale, weight: .bold).monospacedDigit())
                .tracking(-1.5 * scale)
                .foregroundStyle(isNegative ? NotchTheme.negative : NotchTheme.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .frame(height: 56 * scale)
                // Les boutons des deux vues gardent leur place à droite.
                .padding(.trailing, 210 * scale)
            detail.font(.system(size: TextSize.body * scale)).foregroundStyle(NotchTheme.secondary).lineLimit(1)
        }
        .animation(.easeOut(duration: 0.2), value: amount)
        .shadow(color: .black.opacity(0.6), radius: 6)
        .accessibilityElement(children: .combine)
    }

    private var pills: some View {
        HStack(spacing: 6 * scale) {
            ForEach([FinanceView.netWorth, .month]) { option in
                let isOn = option == view
                Button {
                    withAnimation(NotchTheme.openAnimation) {
                        store.view = option
                        store.hoveredPoint = nil
                        hoveredStep = nil
                    }
                } label: {
                    Text(option.label).font(.system(size: TextSize.body * scale, weight: .semibold))
                        .foregroundStyle(isOn ? NotchTheme.onAccent : NotchTheme.text)
                        .padding(.horizontal, 12 * scale).padding(.vertical, 6 * scale)
                        .background(Capsule().fill(isOn ? accent : NotchTheme.track))
                        .contentShape(Capsule())
                }
                .buttonStyle(NotchPressStyle())
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.top, 4 * scale)
        .padding(.trailing, 6 * scale)
    }
}

struct FinanceFormat {
    let currency: String

    func text(_ value: Double) -> String {
        // Un centime de moins que zéro ne s'écrit pas « −0 € ».
        let rounded = value.rounded()
        return (rounded == 0 ? 0 : rounded).formatted(.currency(code: currency).precision(.fractionLength(0)))
    }

    static func moment(days: Int, date: String) -> Text {
        switch days {
        case ...0: return Text("today")
        case 1: return Text("tomorrow")
        case 2...6: return Text("in \(days) days")
        default: return Text("on \(FinanceDate.date(date)?.formatted(.dateTime.day().month(.abbreviated)) ?? date)")
        }
    }
}

// MARK: - Cascade

struct FinanceStep: Equatable, Identifiable {
    enum Kind: CaseIterable { case income, expenses, savings, left }

    let kind: Kind
    /// Hauteurs de 0 (en haut) à 1 (en bas).
    let top, bottom: Double
    /// Où le calcul continue, vers la marche suivante.
    let exit: Double

    var id: Kind { kind }

    /// Des revenus, on retire les charges puis l'épargne ; il reste la dernière marche, sous zéro s'il manque de l'argent.
    static func all(_ month: FinanceSummary.Month) -> [FinanceStep] {
        let afterExpenses = month.income - month.expenses
        let low = min(0, month.left, afterExpenses), high = max(month.income, 0)
        let span = max(high - low, 0.01)
        func y(_ value: Double) -> Double { (high - value) / span }
        return [
            FinanceStep(kind: .income, top: y(month.income), bottom: y(0), exit: y(month.income)),
            FinanceStep(kind: .expenses, top: y(month.income), bottom: y(afterExpenses), exit: y(afterExpenses)),
            FinanceStep(kind: .savings, top: y(afterExpenses), bottom: y(month.left), exit: y(month.left)),
            FinanceStep(kind: .left, top: y(max(month.left, 0)), bottom: y(min(month.left, 0)), exit: y(month.left)),
        ]
    }
}

extension FinanceSummary.Month {
    func amount(_ kind: FinanceStep.Kind) -> Double {
        switch kind {
        case .income: return income
        case .expenses: return expenses
        case .savings: return savings
        case .left: return left
        }
    }
}

private struct FinanceCascade: View {
    let month: FinanceSummary.Month
    let money: FinanceFormat
    @Binding var hovered: FinanceStep.Kind?
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    private static let barsHeight: CGFloat = 56
    private static let gap: CGFloat = 12

    var body: some View {
        HStack(spacing: 0) { ForEach(FinanceStep.all(month)) { column($0) } }
            // L'écart de la dernière marche ne décale pas la cascade.
            .padding(.trailing, -Self.gap * scale)
            .animation(.easeOut(duration: 0.2), value: hovered)
    }

    private func column(_ step: FinanceStep) -> some View {
        let height = Self.barsHeight * scale
        // Une petite part reste visible.
        let bar = max(3 * scale, (step.bottom - step.top) * height)
        return VStack(alignment: .leading, spacing: 7 * scale) {
            RoundedRectangle(cornerRadius: min(7 * scale, bar / 2)).fill(color(step.kind))
                .frame(height: bar)
                .offset(y: min(step.top * height, height - bar))
                .opacity(hovered == nil || hovered == step.kind ? 1 : 0.45)
                .frame(height: height, alignment: .top)
                .padding(.trailing, Self.gap * scale)
                .overlay(alignment: .topTrailing) {
                    if step.kind != .left {
                        NotchTheme.text.opacity(0.4).frame(width: Self.gap * scale, height: 1)
                            .offset(y: min(height - 1, step.exit * height))
                    }
                }
            HStack(spacing: 4 * scale) {
                Text(label(step.kind)).foregroundStyle(NotchTheme.secondary)
                Text(verbatim: money.text(month.amount(step.kind))).fontWeight(.semibold).monospacedDigit()
            }
            .font(.system(size: TextSize.body * scale))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.trailing, 4 * scale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Les colonnes se touchent : la souris passe de l'une à l'autre sans trou.
        .contentShape(Rectangle())
        .onHover { isInside in
            if isInside { hovered = step.kind } else if hovered == step.kind { hovered = nil }
        }
        .accessibilityElement(children: .combine)
    }

    private func label(_ kind: FinanceStep.Kind) -> LocalizedStringKey {
        switch kind {
        case .income: return "Income"
        case .expenses: return "Expenses"
        case .savings: return "Savings"
        case .left: return month.left < 0 ? "Missing" : "Left over"
        }
    }

    private func color(_ kind: FinanceStep.Kind) -> Color {
        switch kind {
        case .income: return Color(rgb: 0xE9EEF7)
        case .expenses: return Color(rgb: 0x5A5D68)
        case .savings: return accent.opacity(0.5)
        case .left: return month.left < 0 ? NotchTheme.negative : accent
        }
    }
}

// MARK: - Courbe

/// La courbe du patrimoine, d'un bord à l'autre de l'encoche, derrière les pages.
struct FinanceBackdrop: View {
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.financeView) private var firstView
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent
    private let store = FinanceStore.shared

    var body: some View {
        let points = (isPreview ? FinanceSummary.example() : store.summary)?.netWorth.map(\.value) ?? []
        GeometryReader { geo in
            if (isPreview ? firstView : store.view) == .netWorth, points.count > 1 {
                FinanceCurve(
                    values: points, selected: store.hoveredPoint ?? points.count - 1,
                    tint: (moduleAccents[NotchViews.finance.rawValue] ?? notchAccent).color
                )
                .frame(height: geo.size.height * 0.46)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, cornerRadiusInsets.opened.top)
        .accessibilityHidden(true)
    }
}

struct FinanceCurve: View {
    /// Marge d'une page de l'encoche, de chaque côté.
    static let pageInset: CGFloat = 18
    private static let dot: CGFloat = 11

    let values: [Double]
    let selected: Int
    let tint: Color

    var body: some View {
        Canvas { context, size in
            let points = Self.points(values, in: size)
            let line = Self.path(points)
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(
                area, with: .linearGradient(
                    Gradient(colors: [tint.opacity(0.46), tint.opacity(0.05)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            guard points.indices.contains(selected) else { return }
            let x = min(size.width - Self.dot, max(Self.dot, points[selected].x)), y = points[selected].y
            context.stroke(
                Path { $0.move(to: CGPoint(x: x, y: y)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                with: .color(.white.opacity(0.35)), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: x - Self.dot / 2, y: y - Self.dot / 2, width: Self.dot, height: Self.dot)), with: .color(.white))
        }
    }

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else { return [] }
        let top: CGFloat = 12, bottom = size.height * 0.23
        return values.enumerated().map { index, value in
            // Patrimoine stable : une ligne à mi-hauteur.
            let level = high > low ? (value - low) / (high - low) : 0.5
            return CGPoint(
                x: size.width * CGFloat(index) / CGFloat(values.count - 1),
                y: size.height - bottom - CGFloat(level) * (size.height - top - bottom))
        }
    }

    /// Courbe lissée qui passe par tous les points.
    static func path(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for index in 1..<max(1, points.count) {
                let start = points[index - 1], end = points[index]
                let before = points[max(0, index - 2)], after = points[min(points.count - 1, index + 1)]
                path.addCurve(
                    to: end,
                    control1: CGPoint(x: start.x + (end.x - before.x) / 6, y: start.y + (end.y - before.y) / 6),
                    control2: CGPoint(x: end.x - (after.x - start.x) / 6, y: end.y - (after.y - start.y) / 6))
            }
        }
    }
}
