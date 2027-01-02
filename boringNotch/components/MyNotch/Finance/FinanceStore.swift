//
//  FinanceStore.swift
//  MyNotch
//
//  Le résumé que MyMoney partage, lu sans jamais être modifié. Le bac à sable n'ouvre que son dossier.
//

import AppKit
import Defaults
import SwiftUI

enum FinanceView: String, CaseIterable, Identifiable, Defaults.Serializable {
    case month, netWorth

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .month: return "This month"
        case .netWorth: return "Net worth"
        }
    }
}

extension Defaults.Keys {
    static let showFinance = Key<Bool>("showFinance", default: true)
    /// La vue montrée à l'ouverture de l'encoche.
    static let financeView = Key<FinanceView>("financeView", default: .month)
}

/// MyMoney : l'onglet n'est proposé que si elle est installée.
enum MoneyApp {
    private static let bundleID = "com.alois.MyMoney"
    private static var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }

    // ponytail: lu une fois au lancement ; MyMoney installée ensuite apparaît au prochain lancement de MyNotch.
    // Si ça gêne : relire à NSWorkspace.didLaunchApplicationNotification.
    static let isInstalled = url != nil

    @MainActor
    static func open() {
        guard let url else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

/// Le format écrit par MyMoney (NotchShare.swift). Mois en « AAAA-MM », dates en « AAAA-MM-JJ ».
struct FinanceSummary: Codable, Equatable {
    static let supportedVersion = 1

    struct Point: Codable, Equatable { let month: String; let value: Double }
    struct Month: Codable, Equatable {
        let month: String
        let income, expenses, savings: Double
        var left: Double { income - expenses - savings }
        var isEmpty: Bool { income <= 0 && expenses <= 0 && savings <= 0 }
    }
    struct Payment: Codable, Equatable { let label: String; let date: String; let isSavings: Bool }

    let version: Int
    let currency: String
    let netWorth: [Point]
    let months: [Month]
    let upcoming: [Payment]

    func month(at date: Date) -> Month? { months.first { $0.month == FinanceDate.monthKey(date) } }

    func next(after date: Date) -> Payment? {
        let today = FinanceDate.dayKey(date)
        return upcoming.filter { $0.date >= today }.min { $0.date < $1.date }
    }

    /// Le prochain virement d'épargne du mois.
    func nextSavings(after date: Date) -> Payment? {
        let today = FinanceDate.dayKey(date), month = FinanceDate.monthKey(date)
        return upcoming.filter { $0.isSavings && $0.date >= today && $0.date.hasPrefix(month) }.min { $0.date < $1.date }
    }

    /// Prélèvements du mois pas encore passés, sans les virements d'épargne.
    func remaining(at date: Date) -> Int {
        let today = FinanceDate.dayKey(date), month = FinanceDate.monthKey(date)
        return upcoming.filter { !$0.isSavings && $0.date >= today && $0.date.hasPrefix(month) }.count
    }

    /// Variation entre le premier et le dernier mois ; nil si elle n'a pas de sens.
    var change: Double? {
        guard netWorth.count > 1, let first = netWorth.first?.value, first > 0, let last = netWorth.last?.value else { return nil }
        return last / first - 1
    }
}

enum FinanceDate {
    /// Les clés de MyMoney suivent le calendrier grégorien, quel que soit celui du Mac.
    private static let calendar = Calendar(identifier: .gregorian)

    static func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func monthKey(_ date: Date) -> String { String(dayKey(date).prefix(7)) }

    /// « AAAA-MM » ou « AAAA-MM-JJ ».
    static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard (2...3).contains(parts.count), (1...12).contains(parts[1]) else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts.count == 3 ? parts[2] : 1))
    }

    static func monthName(_ key: String) -> String { date(key)?.formatted(.dateTime.month(.wide)) ?? key }

    static func days(from: Date, to key: String) -> Int? {
        date(key).flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: $0).day }
    }
}

@MainActor
@Observable
final class FinanceStore {
    enum State: Equatable {
        /// Le réglage est coupé dans MyMoney, ou elle n'a encore rien écrit.
        case unlinked
        case unreadable
        case newerFormat
        case ready(FinanceSummary)
    }

    static let shared = FinanceStore()

    private(set) var state = State.unlinked
    /// La vue affichée, et ce que la souris montre : partagées entre l'onglet et sa courbe de fond.
    var view = Defaults[.financeView]
    var hoveredPoint: Int?

    private let file: URL
    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?
    private static let maximumSize = 1_000_000

    init(file: URL = FinanceStore.sharedFile) { self.file = file }

    /// Le vrai dossier de départ : dans le bac à sable, NSHomeDirectory() donne celui du conteneur.
    nonisolated static var sharedFile: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/MyMoney/Partage/mynotch.json")
    }

    var summary: FinanceSummary? { if case .ready(let summary) = state { summary } else { nil } }

    func start() {
        view = Defaults[.financeView]
        hoveredPoint = nil
        reload()
        watch()
    }

    func stop() {
        watcher?.cancel()
        watcher = nil
        hoveredPoint = nil
    }

    func reload() {
        let read = Self.read(file)
        if read != state { state = read }
    }

    #if DEBUG
    /// Chiffres inventés des contrôles.
    func replace(with example: State) { state = example }
    #endif

    static func read(_ file: URL) -> State {
        guard FileManager.default.fileExists(atPath: file.path) else { return .unlinked }
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumSize,
              let data = try? Data(contentsOf: file) else { return .unreadable }
        return decode(data)
    }

    static func decode(_ data: Data) -> State {
        struct Header: Decodable { let version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return .unreadable }
        guard header.version <= FinanceSummary.supportedVersion else { return .newerFormat }
        guard let summary = try? JSONDecoder().decode(FinanceSummary.self, from: data) else { return .unreadable }
        return .ready(summary)
    }

    /// Le dossier et non le fichier : MyMoney remplace le fichier à chaque écriture.
    /// Pas encore créé : il sera relu à la prochaine ouverture de l'encoche.
    private func watch() {
        guard watcher == nil else { return }
        let descriptor = Darwin.open(file.deletingLastPathComponent().path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.reload() } }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watcher = source
    }
}

extension FinanceSummary {
    /// Chiffres inventés, pour l'aperçu des réglages.
    static func example(at date: Date = Date(), income: Double = 1850) -> FinanceSummary {
        let calendar = Calendar(identifier: .gregorian)
        let months = (-6...0).compactMap { calendar.date(byAdding: .month, value: $0, to: date) }.map(FinanceDate.monthKey)
        let soon = calendar.date(byAdding: .day, value: 1, to: date) ?? date
        return FinanceSummary(
            version: supportedVersion, currency: "EUR",
            netWorth: zip(months, [10640, 10920, 11180, 11090, 11560, 12050, 12480]).map(Point.init),
            months: [Month(month: FinanceDate.monthKey(date), income: income, expenses: 807, savings: 250)],
            upcoming: [Payment(label: String(localized: "Transport"), date: FinanceDate.dayKey(soon), isSavings: false)])
    }
}
