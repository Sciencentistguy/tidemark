import CSensors
import Foundation
import IOKit

struct CPUReader {
    struct Ticks: Equatable {
        var user: UInt32
        var system: UInt32
        var idle: UInt32
        var nice: UInt32
    }

    private let host = mach_host_self()
    private let coreKinds = Self.readCoreKinds()
    private var previous: [Ticks] = []
    private var lastSample: (sample: CPUSample, time: TimeInterval)?

    /// Returns `nil` the first time, as usage is measured between two reads.
    mutating func read(at time: TimeInterval) -> CPUSample? {
        if let lastSample, time - lastSample.time < CounterRate.minimumInterval { return lastSample.sample }
        let current = readTicks()
        defer { previous = current }
        guard !current.isEmpty, current.count == previous.count else { return nil }

        let usages = zip(previous, current).map(Self.usage)
        let cores = usages.enumerated().map { index, usage in
            CPUSample.Core(id: index, kind: coreKinds[index] ?? .unknown, usage: usage.user + usage.system)
        }
        var loads = [Double](repeating: 0, count: 3)
        getloadavg(&loads, 3)
        let bootTime = sysctlValue("kern.boottime", initial: timeval())
        let sample = CPUSample(
            user: usages.map(\.user).reduce(0, +) / Double(usages.count),
            system: usages.map(\.system).reduce(0, +) / Double(usages.count),
            cores: cores,
            loadAverages: loads,
            uptime: bootTime.map { Date().timeIntervalSince1970 - Double($0.tv_sec) } ?? 0
        )
        lastSample = (sample, time)
        return sample
    }

    /// The kernel's 32-bit tick counters wrap, hence the wrapping subtraction.
    static func usage(from old: Ticks, to new: Ticks) -> (user: Double, system: Double) {
        let user = Double(new.user &- old.user) + Double(new.nice &- old.nice)
        let system = Double(new.system &- old.system)
        let total = user + system + Double(new.idle &- old.idle)
        return total == 0 ? (0, 0) : (user / total, system / total)
    }

    private func readTicks() -> [Ticks] {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount) == KERN_SUCCESS,
              let info
        else { return [] }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(CSensorsTaskSelf(), vm_address_t(bitPattern: info), size)
        }
        return (0..<Int(coreCount)).map { core in
            let states = info + core * Int(CPU_STATE_MAX)
            func ticks(_ state: Int32) -> UInt32 { UInt32(bitPattern: states[Int(state)]) }
            return Ticks(
                user: ticks(CPU_STATE_USER), system: ticks(CPU_STATE_SYSTEM),
                idle: ticks(CPU_STATE_IDLE), nice: ticks(CPU_STATE_NICE)
            )
        }
    }

    private static func readCoreKinds() -> [Int: CPUSample.CoreKind] {
        var kinds: [Int: CPUSample.CoreKind] = [:]
        Registry.forEachChild(ofPath: "IODeviceTree:/cpus", plane: "IODeviceTree") { entry in
            guard let index = Registry.property("logical-cpu-id", of: entry, as: Int.self),
                  let type = Registry.property("cluster-type", of: entry, as: Data.self)
            else { return }
            let letter = String(decoding: type.prefix { $0 != 0 }, as: UTF8.self)
            kinds[index] = CPUSample.CoreKind(rawValue: letter) ?? .unknown
        }
        return kinds
    }
}
