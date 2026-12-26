//
//  MacMonitor.swift
//  MyNotch
//
//  Processeur, mémoire et réseau. Rien n'est mesuré tant que personne ne regarde.
//

import Darwin
import Defaults
import SwiftUI

enum MacMetric: String, CaseIterable, Identifiable, Defaults.Serializable {
    case processor, memory, network

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .processor: return "Processor"
        case .memory: return "Memory"
        case .network: return "Network"
        }
    }

    var color: Color {
        switch self {
        case .processor: return Color(rgb: 0x8DB8FF)
        case .memory: return Color(rgb: 0xBCA4FF)
        case .network: return Color(rgb: 0xFFB57E)
        }
    }
}

extension Defaults.Keys {
    static let showMac = Key<Bool>("showMac", default: true)
    static let macMetric = Key<MacMetric>("macMetric", default: .processor)
}

struct MacSample: Equatable {
    /// Parts de 0 à 1.
    var processor: Double
    var memory: Double
    /// Octets par seconde.
    var received: Double
    var sent: Double
}

/// Les compteurs du système, lus sans aucune autorisation.
enum MacCounters {
    private static let host = mach_host_self()

    static func processor() -> (busy: UInt64, total: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        let busy = UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3)
        return (busy, busy + UInt64(ticks.2))
    }

    /// Même calcul que le Moniteur d'activité : apps, système et mémoire compressée.
    static func usedMemory() -> UInt64? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let apps = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        return (apps + UInt64(info.wire_count) + UInt64(info.compressor_page_count)) * UInt64(getpagesize())
    }

    /// Wi-Fi et Ethernet (`en…`). Les tunnels compteraient deux fois les mêmes octets.
    static func network() -> (received: UInt64, sent: UInt64)? {
        var query: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&query, 6, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&query, 6, &buffer, &length, nil, 0) == 0 else { return nil }
        var received: UInt64 = 0, sent: UInt64 = 0
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(message.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                        received += message.ifm_data.ifi_ibytes
                        sent += message.ifm_data.ifi_obytes
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return (received, sent)
    }
}

@MainActor
@Observable
final class MacMonitor {
    static let shared = MacMonitor()
    static let length = 40
    static let totalMemory = ProcessInfo.processInfo.physicalMemory
    static let cores = ProcessInfo.processInfo.processorCount

    private(set) var samples: [MacSample] = []
    private(set) var lastDate = Date.distantPast
    var current: MacSample? { samples.last }

    @ObservationIgnored private var viewers: [String: TimeInterval] = [:]
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var before: (date: Date, processor: (busy: UInt64, total: UInt64), network: (received: UInt64, sent: UInt64))?

    /// Le panneau ouvert mesure souvent, l'encoche fermée moins souvent.
    func watch(_ viewer: String, every interval: TimeInterval) {
        viewers[viewer] = interval
        guard loop == nil else { return }
        before = nil
        measure()
        loop = Task { [weak self] in
            // Une première valeur vite, puis au rythme demandé.
            try? await Task.sleep(for: .milliseconds(250))
            while !Task.isCancelled {
                self?.measure()
                try? await Task.sleep(for: .seconds(self?.interval ?? 1))
            }
        }
    }

    func leave(_ viewer: String) {
        viewers[viewer] = nil
        guard viewers.isEmpty else { return }
        loop?.cancel()
        loop = nil
    }

    var isMeasuring: Bool { loop != nil }
    var interval: TimeInterval { viewers.values.min() ?? 1 }

    private func measure() {
        guard let processor = MacCounters.processor(), let memory = MacCounters.usedMemory() else { return }
        let network = MacCounters.network() ?? (0, 0), now = Date()
        defer { before = (now, processor, network) }
        guard let before else { return }
        let ticks = processor.total &- before.processor.total, seconds = max(0.05, now.timeIntervalSince(before.date))
        // Un compteur qui recule (interface débranchée) vaut zéro.
        func rate(_ new: UInt64, _ old: UInt64) -> Double { new > old ? Double(new - old) / seconds : 0 }
        let sample = MacSample(
            processor: ticks > 0 && ticks < .max / 2 ? min(1, Double(processor.busy &- before.processor.busy) / Double(ticks)) : 0,
            memory: min(1, Double(memory) / Double(Self.totalMemory)),
            received: rate(network.received, before.network.received), sent: rate(network.sent, before.network.sent))
        samples = Array((samples + [sample]).suffix(Self.length))
        lastDate = now
    }

    /// Pour l'aperçu des réglages.
    static let example: [MacSample] = (0..<length).map { index in
        let t = Double(index)
        return MacSample(
            processor: 0.34 + 0.16 * sin(t / 5) + 0.07 * sin(t / 1.9), memory: 0.57 + 0.03 * sin(t / 9),
            received: 14e6 + 11e6 * sin(t / 3.4) * sin(t / 11), sent: 2e6)
    }
}
