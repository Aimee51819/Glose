import Darwin
import Foundation
#if os(iOS)
import os
#endif

public enum MemoryPressureLevel: String, Sendable, Equatable {
    case normal
    case elevated
    case critical

    public func title(in lang: AppLanguage) -> String {
        switch self {
        case .normal: return tr("内存充足", en: "Memory OK", fr: "Mémoire OK", es: "Memoria OK", in: lang)
        case .elevated: return tr("内存偏高", en: "Memory High", fr: "Mémoire élevée", es: "Memoria alta", in: lang)
        case .critical: return tr("内存紧张", en: "Memory Low", fr: "Mémoire faible", es: "Memoria baja", in: lang)
        }
    }
}

public struct MemorySnapshot: Sendable, Equatable {
    public let footprintBytes: UInt64
    public let availableBytes: UInt64
    public let physicalMemoryBytes: UInt64
    public let pressure: MemoryPressureLevel

    public var footprintMB: Int { Int(footprintBytes / (1024 * 1024)) }
    public var availableMB: Int { Int(availableBytes / (1024 * 1024)) }

    public init(footprintBytes: UInt64, availableBytes: UInt64, physicalMemoryBytes: UInt64) {
        self.footprintBytes = footprintBytes
        self.availableBytes = availableBytes
        self.physicalMemoryBytes = physicalMemoryBytes
        self.pressure = MemoryGuard.classify(availableBytes: availableBytes)
    }
}

/// Guards iOS Jetsam limits (especially on 8 GB iPhone 15 Pro Max) so local Core ML
/// and Metal GGUF models never overlap memory spikes or get silently killed.
public enum MemoryGuard {
    public static let hyMTMinimumHeadroomBytes: UInt64 = 1_650 * 1024 * 1024 // ~1.65 GB required before loading Hy-MT3
    public static let nemotronMinimumHeadroomBytes: UInt64 = 1_050 * 1024 * 1024 // ~1.05 GB required before loading Nemotron
    public static let elevatedAvailableThresholdBytes: UInt64 = 900 * 1024 * 1024
    public static let criticalAvailableThresholdBytes: UInt64 = 500 * 1024 * 1024

    public static func classify(availableBytes: UInt64) -> MemoryPressureLevel {
        if availableBytes < criticalAvailableThresholdBytes { return .critical }
        if availableBytes < elevatedAvailableThresholdBytes { return .elevated }
        return .normal
    }

    public static func currentFootprintBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return UInt64(info.phys_footprint)
    }

    public static func currentAvailableBytes() -> UInt64 {
        #if os(iOS)
        let limitHeadroom = UInt64(os_proc_available_memory())
        if limitHeadroom > 0 { return limitHeadroom }
        // 0 means there is no per-process memory limit (iPhone/iPad app on a Mac, Simulator): fall back
        // to free physical memory, otherwise local models would be refused with "0 MB available".
        #endif
        let total = ProcessInfo.processInfo.physicalMemory
        let used = currentFootprintBytes()
        return total > used ? total - used : 0
    }

    public static func snapshot() -> MemorySnapshot {
        MemorySnapshot(
            footprintBytes: currentFootprintBytes(),
            availableBytes: currentAvailableBytes(),
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
    }

    public static var isBelow8GBPhysicalRAM: Bool {
        // 8 GB iOS devices report ~7.5-7.8 GB physical memory; 6 GB devices report ~5.6-5.8 GB.
        ProcessInfo.processInfo.physicalMemory < 7_200_000_000
    }

    /// The device has less memory than `gigabytes` (devices report a little under their nominal size:
    /// 8 GB ≈ 7.5–7.8 GB, 6 GB ≈ 5.6–5.8 GB).
    public static func isBelow(gigabytes: Int) -> Bool {
        Double(ProcessInfo.processInfo.physicalMemory) < Double(gigabytes) * 0.9e9
    }

    public static var physicalMemoryGB: Int {
        Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0).rounded())
    }

    public static func canSafelyLoadHyMT(availableBytes: UInt64 = currentAvailableBytes()) -> Bool {
        availableBytes >= hyMTMinimumHeadroomBytes
    }

    public static func canSafelyLoadNemotron(availableBytes: UInt64 = currentAvailableBytes()) -> Bool {
        availableBytes >= nemotronMinimumHeadroomBytes
    }
}
