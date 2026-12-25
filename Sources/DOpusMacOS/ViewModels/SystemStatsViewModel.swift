import DOpusCore
import Foundation
import Darwin

@MainActor
final class SystemStatsViewModel: ObservableObject {
    @Published var cpuUsagePercent: Double = 0
    @Published var usedMemoryBytes: UInt64 = 0
    @Published var totalMemoryBytes: UInt64 = 0

    nonisolated(unsafe) private var timer: Timer?
    private var previousCPULoad: host_cpu_load_info_data_t?

    init() {
        totalMemoryBytes = ProcessInfo.processInfo.physicalMemory
    }

    deinit {
        timer?.invalidate()
    }

    func start() {
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    var cpuText: String {
        String(format: "CPU %.1f%%", cpuUsagePercent)
    }

    var memoryText: String {
        let used = ByteCountFormatter.string(fromByteCount: Int64(usedMemoryBytes), countStyle: .memory)
        let total = ByteCountFormatter.string(fromByteCount: Int64(totalMemoryBytes), countStyle: .memory)
        let percent = totalMemoryBytes > 0 ? (Double(usedMemoryBytes) / Double(totalMemoryBytes) * 100.0) : 0
        return String(format: "Memory %@ / %@ (%.1f%%)", used, total, percent)
    }

    private func refresh() {
        if let cpu = readCPULoad() {
            if let previous = previousCPULoad {
                let user = Double(cpu.cpu_ticks.0 &- previous.cpu_ticks.0)
                let sys = Double(cpu.cpu_ticks.1 &- previous.cpu_ticks.1)
                let idle = Double(cpu.cpu_ticks.2 &- previous.cpu_ticks.2)
                let nice = Double(cpu.cpu_ticks.3 &- previous.cpu_ticks.3)
                let total = user + sys + idle + nice
                if total > 0 {
                    cpuUsagePercent = ((user + sys + nice) / total) * 100.0
                }
            }
            previousCPULoad = cpu
        }

        if let used = readUsedMemoryBytes() {
            usedMemoryBytes = used
        }
    }

    private func readCPULoad() -> host_cpu_load_info_data_t? {
        var cpuInfo = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &cpuInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }

        guard result == KERN_SUCCESS else { return nil }
        return cpuInfo
    }

    private func readUsedMemoryBytes() -> UInt64? {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }

        guard result == KERN_SUCCESS else { return nil }

        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }

        let active = UInt64(vmStats.active_count)
        let inactive = UInt64(vmStats.inactive_count)
        let wired = UInt64(vmStats.wire_count)
        let compressed = UInt64(vmStats.compressor_page_count)
        let usedPages = active + inactive + wired + compressed
        return usedPages * UInt64(pageSize)
    }
}
