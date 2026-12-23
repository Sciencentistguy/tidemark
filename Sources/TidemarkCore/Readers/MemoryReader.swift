import Foundation

struct MemoryReader {
    private let host = mach_host_self()

    func read() -> MemorySample? {
        var statistics = vm_statistics64()
        let words = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(words)
        let status = withUnsafeMutablePointer(to: &statistics) {
            $0.withMemoryRebound(to: integer_t.self, capacity: words) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }

        let pageSize = UInt64(getpagesize())
        let purgeable = UInt64(statistics.purgeable_count)
        let anonymous = UInt64(statistics.internal_page_count)
        return MemorySample(
            physical: ProcessInfo.processInfo.physicalMemory,
            app: (anonymous - min(purgeable, anonymous)) * pageSize,
            wired: UInt64(statistics.wire_count) * pageSize,
            compressed: UInt64(statistics.compressor_page_count) * pageSize,
            cached: (UInt64(statistics.external_page_count) + purgeable) * pageSize,
            swapUsed: sysctlValue("vm.swapusage", initial: xsw_usage())?.xsu_used ?? 0,
            pressure: sysctlValue("kern.memorystatus_level", initial: Int32(0)).map { 1 - Double($0) / 100 },
            pressureLevel: readPressureLevel()
        )
    }

    private func readPressureLevel() -> MemorySample.PressureLevel {
        switch sysctlValue("kern.memorystatus_vm_pressure_level", initial: Int32(1)) {
        case 4: .critical
        case 2: .warning
        default: .normal
        }
    }
}
