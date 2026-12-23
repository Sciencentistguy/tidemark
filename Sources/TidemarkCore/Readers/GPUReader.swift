import Foundation

struct GPUReader {
    func read() -> GPUSample? {
        var busiest: GPUSample?
        Registry.forEachService(matching: "IOAccelerator") { entry in
            guard let statistics = Registry.property("PerformanceStatistics", of: entry, as: [String: Any].self),
                  let usage = Self.fraction("Device Utilization %", in: statistics),
                  usage >= busiest?.usage ?? 0
            else { return }
            busiest = GPUSample(
                usage: usage,
                renderer: Self.fraction("Renderer Utilization %", in: statistics),
                tiler: Self.fraction("Tiler Utilization %", in: statistics),
                memoryInUse: (statistics["In use system memory"] as? NSNumber)?.uint64Value
            )
        }
        return busiest
    }

    private static func fraction(_ key: String, in statistics: [String: Any]) -> Double? {
        (statistics[key] as? NSNumber).map { min($0.doubleValue / 100, 1) }
    }
}
