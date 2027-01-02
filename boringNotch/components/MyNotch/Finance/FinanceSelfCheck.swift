//
//  FinanceSelfCheck.swift
//  MyNotch
//
//  Contrôle de l'onglet Finance, lancé par --notch-check (Debug seulement) ; images : --part finance.
//

#if DEBUG
import Defaults
import SwiftUI

extension NotchSelfCheck {
    static func checkFinanceRules() {
        let json = """
            {"version":1,"currency":"EUR","netWorth":[{"month":"2026-12","value":1000},{"month":"2027-01","value":1100}],
            "months":[{"month":"2027-01","income":1850,"expenses":807,"savings":250}],
            "upcoming":[{"label":"Loyer","date":"2027-01-05","isSavings":false},{"label":"Livret A","date":"2027-01-25","isSavings":true},
            {"label":"Loyer","date":"2027-02-05","isSavings":false}]}
            """
        guard case .ready(let summary) = FinanceStore.decode(Data(json.utf8)), let month = summary.months.first,
              let fifth = FinanceDate.date("2027-01-05"), let sixth = FinanceDate.date("2027-01-06"),
              let may = FinanceDate.date("2027-05-02") else { return expect(false, "finance : résumé lu") }
        expect(month.left == 793, "finance : reste = revenus − charges − épargne")
        expect(summary.next(after: fifth)?.date == "2027-01-05" && summary.next(after: sixth)?.label == "Livret A", "finance : prochain prélèvement, le jour même compris")
        expect(summary.remaining(at: fifth) == 1 && summary.remaining(at: sixth) == 0, "finance : prélèvements restants du mois")
        expect(summary.nextSavings(after: sixth)?.date == "2027-01-25", "finance : virement d'épargne à venir")
        expect(FinanceDate.days(from: sixth.addingTimeInterval(80_000), to: "2027-01-07") == 1, "finance : demain, même tard le soir")
        expect(summary.month(at: may) == nil, "finance : mois absent repéré")
        expect(summary.change.map { abs($0 - 0.1) < 1e-9 } == true, "finance : variation du patrimoine")
        expect(FinanceStore.decode(Data("{\"version\":2}".utf8)) == .newerFormat, "finance : format plus récent refusé")
        expect(FinanceStore.decode(Data("{".utf8)) == .unreadable && FinanceStore.decode(Data("{\"version\":1}".utf8)) == .unreadable, "finance : fichier abîmé refusé")
        let steps = FinanceStep.all(month)
        expect(steps[0].bottom == 1 && steps[3].bottom == 1 && abs(steps[3].top - steps[2].bottom) < 1e-9, "finance : les marches se suivent")
        let red = FinanceStep.all(.init(month: "2027-01", income: 950, expenses: 807, savings: 250))
        expect(red[3].bottom == 1 && red[3].top == red[0].bottom && red[0].bottom < 1, "finance : le manque passe sous zéro")
        let none = FinanceStep.all(.init(month: "2027-01", income: 0, expenses: 807, savings: 0))
        expect(none.allSatisfy { (0...1).contains($0.top) && (0...1).contains($0.bottom) && $0.top <= $0.bottom }, "finance : sans revenus, rien ne déborde")
        expect(FinanceFormat(currency: "EUR").text(-0.2) == FinanceFormat(currency: "EUR").text(0), "finance : pas de « −0 € »")
        expect(NotchViews.available(order: [], tools: .withPomodoro, hasMoney: false).contains(.finance) == false, "finance : pas d'onglet sans MyMoney")
    }

    /// Un faux résumé dans un dossier temporaire, puis l'onglet en images.
    static func checkFinance() async {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent("mynotch.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let live = FinanceStore(file: file)
        live.start()
        expect(live.state == .unlinked, "finance : sans fichier, pas relié")
        try? JSONEncoder().encode(FinanceSummary.example()).write(to: file, options: .atomic)
        await pause(0.4)
        expect(live.summary == .example(), "finance : résumé lu dès qu'il est écrit")
        try? JSONEncoder().encode(FinanceSummary.example(income: 950)).write(to: file, options: .atomic)
        await pause(0.4)
        expect(live.summary?.months.first?.left == -107, "finance : mise à jour en direct")
        try? FileManager.default.removeItem(at: file)
        await pause(0.4)
        expect(live.state == .unlinked, "finance : réglage coupé, plus rien d'affiché")
        live.stop()

        // Le vrai dossier : lisible, mais ni data2.json ni l'écriture.
        let shared = FinanceStore.sharedFile.deletingLastPathComponent()
        let private2 = shared.deletingLastPathComponent().appendingPathComponent("data2.json")
        expect((try? Data(contentsOf: private2)) == nil, "finance : les données complètes de MyMoney restent fermées")
        expect((try? Data("x".utf8).write(to: shared.appendingPathComponent("essai"))) == nil, "finance : MyNotch ne peut rien écrire chez MyMoney")

        // Si MyMoney partage vraiment : son fichier doit se lire. Aucun montant n'est écrit dans le journal.
        if FileManager.default.fileExists(atPath: FinanceStore.sharedFile.path) {
            let real = FinanceStore(file: FinanceStore.sharedFile)
            real.reload()
            expect(real.summary?.month(at: Date()) != nil, "finance : résumé écrit par MyMoney lu, mois courant présent")
        }

        guard NotchViews.enabled.contains(.finance) else { return expect(false, "finance : onglet affiché") }
        let store = FinanceStore.shared
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        let window = BoringNotchSkyLightWindow(
            contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: ContentView().environmentObject(vm))
        window.orderFrontRegardless()
        await pause(2)
        vm.open(on: .finance)
        await pause(1)
        for (name, state) in [
            ("mois", FinanceStore.State.ready(.example())), ("rouge", .ready(.example(income: 950))), ("pas-relie", .unlinked),
        ] {
            store.show(state)
            await pause(0.5)
            photo([window], "finance-\(name)")
        }
        store.show(.ready(.example()))
        store.view = .netWorth
        await pause(0.6)
        photo([window], "finance-patrimoine")
        store.hoveredPoint = 2
        await pause(0.4)
        photo([window], "finance-survol")
        window.orderOut(nil)
    }
}

extension FinanceStore {
    func show(_ example: State) { replace(with: example) }
}
#endif
