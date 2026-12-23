import CSensors
import Foundation
import IOKit

/// Reads temperatures from the HID event system, and fans and power from the SMC.
final class SensorReader {
    private struct Thermometer {
        let sensor: CFTypeRef
        let group: SensorGroup
    }

    private let connection = CSensorsSMCOpen()
    private let thermalClient = CSensorsThermalClientCreate()
    private lazy var thermometers = findThermometers()
    private var schedule = DetailSchedule()
    private var temperatures: [SensorGroup: SensorSample.Temperature] = [:]
    private var fans: [SensorSample.Fan] = []
    private var systemPower: Double?

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    func read(at time: TimeInterval, isOpen: Bool) -> SensorSample {
        if schedule.isDue(at: time, isOpen: isOpen) {
            temperatures = readTemperatures(of: thermometers)
            fans = readFans()
            systemPower = smcValue("PSTR")
        } else {
            // The menu bar shows the processor's temperature, or the hottest of any if there is none.
            let processor = thermometers.filter { $0.group == .processor }
            let current = readTemperatures(of: processor.isEmpty ? thermometers : processor)
            temperatures.merge(current) { $1 }
        }
        return SensorSample(
            temperatures: SensorGroup.allCases.compactMap { temperatures[$0] }, fans: fans, systemPower: systemPower
        )
    }

    private func findThermometers() -> [Thermometer] {
        let sensors = thermalClient.flatMap(CSensorsThermalClientCopySensors) as? [CFTypeRef] ?? []
        return sensors.compactMap { sensor in
            guard let name = CSensorsCopyName(sensor) as String?, let group = SensorGroup(sensorName: name)
            else { return nil }
            return Thermometer(sensor: sensor, group: group)
        }
    }

    private func readTemperatures(of thermometers: [Thermometer]) -> [SensorGroup: SensorSample.Temperature] {
        var readings: [SensorGroup: [Double]] = [:]
        for thermometer in thermometers {
            var celsius = 0.0
            // Sensors that are powered down report zero or negative values.
            guard CSensorsReadTemperature(thermometer.sensor, &celsius), (1...130).contains(celsius) else { continue }
            readings[thermometer.group, default: []].append(celsius)
        }
        return readings.reduce(into: [:]) { temperatures, reading in
            let (group, values) = reading
            temperatures[group] = .init(
                group: group, average: values.reduce(0, +) / Double(values.count), maximum: values.max() ?? 0
            )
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
