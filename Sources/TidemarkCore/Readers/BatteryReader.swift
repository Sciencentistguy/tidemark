import Foundation
import IOKit.ps

struct BatteryReader {
    private struct Details {
        var health: Double?
        var cycleCount: Int?
        var power: Double?
    }

    private var details = Details()
    private var schedule = DetailSchedule()

    /// Returns `nil` on Macs without a battery.
    mutating func read(at time: TimeInterval, isOpen: Bool) -> BatterySample? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        let descriptions = sources.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }
        guard let battery = descriptions.first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
              let current = battery[kIOPSCurrentCapacityKey] as? Double,
              let maximum = battery[kIOPSMaxCapacityKey] as? Double, maximum > 0
        else { return nil }

        let isCharging = battery[kIOPSIsChargingKey] as? Bool ?? false
        let minutes = battery[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Double ?? 0
        if schedule.isDue(at: time, isOpen: isOpen) { details = readDetails() }
        return BatterySample(
            charge: current / maximum,
            isCharging: isCharging,
            isOnMains: battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
            timeRemaining: minutes > 0 ? minutes * 60 : nil,
            health: details.health,
            cycleCount: details.cycleCount,
            power: details.power
        )
    }

    private func readDetails() -> Details {
        var details = Details()
        Registry.forEachService(matching: "AppleSmartBattery") { entry in
            // macOS 27 moved the capacities into a nested dictionary.
            let nested = Registry.property("BatteryData", of: entry, as: [String: Any].self) ?? [:]
            func number(_ key: String) -> NSNumber? {
                Registry.property(key, of: entry, as: NSNumber.self) ?? nested[key] as? NSNumber
            }
            if let design = number("DesignCapacity")?.doubleValue, design > 0,
               let capacity = (number("NominalChargeCapacity") ?? number("AppleRawMaxCapacity"))?.doubleValue {
                details.health = min(capacity / design, 1)
            }
            details.cycleCount = number("CycleCount")?.intValue
            if let millivolts = number("Voltage")?.doubleValue, let milliamps = number("Amperage")?.int64Value {
                details.power = millivolts * Double(milliamps) / 1_000_000
            }
        }
        return details
    }
}
