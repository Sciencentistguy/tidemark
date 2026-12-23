import CSensors
import Foundation
import IOKit

/// Reads temperatures from the HID event system, and fans and power from the SMC.
final class SensorReader {
    private let connection = CSensorsSMCOpen()
    private let thermalClient = CSensorsThermalClientCreate()

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    func read() -> SensorSample {
        SensorSample(temperatures: readTemperatures(), fans: readFans(), systemPower: smcValue("PSTR"))
    }

    private func readTemperatures() -> [SensorSample.Temperature] {
        guard let thermalClient else { return [] }
        var readings: [SensorGroup: [Double]] = [:]
        CSensorsEnumerateTemperatures(thermalClient) { name, celsius in
            // Sensors that are powered down report zero or negative values.
            guard (1...130).contains(celsius), let group = SensorGroup(sensorName: String(cString: name)) else { return }
            readings[group, default: []].append(celsius)
        }
        return SensorGroup.allCases.compactMap { group in
            guard let values = readings[group], let maximum = values.max() else { return nil }
            return .init(group: group, average: values.reduce(0, +) / Double(values.count), maximum: maximum)
        }
    }

    private func readFans() -> [SensorSample.Fan] {
        (0..<Int(smcValue("FNum") ?? 0)).compactMap { index in
            guard let speed = smcValue("F\(index)Ac") else { return nil }
            return .init(id: index, speed: speed, maximum: smcValue("F\(index)Mx") ?? 0)
        }
    }

    private func smcValue(_ key: String) -> Double? {
        var value = 0.0
        return connection != 0 && CSensorsSMCRead(connection, key, &value) ? value : nil
    }
}
