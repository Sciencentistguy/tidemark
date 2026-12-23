import Foundation
import Testing
@testable import TidemarkCore

private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

@Suite struct FormatTests {
    @Test(arguments: [
        (0, "0 B/s"), (999, "999 B/s"), (999.7, "1.0 KB/s"), (1500, "1.5 KB/s"),
        (12_345_678, "12 MB/s"), (-5, "0 B/s"),
    ])
    func rates(value: Double, expected: String) {
        #expect(Format.rate(value) == expected)
    }

    @Test func bitsAreEightTimesBytes() {
        #expect(Format.rate(1_000_000, inBits: true) == "8.0 Mb/s")
    }

    @Test func memoryUsesBinaryUnits() {
        #expect(Format.memory(64 << 30) == "64 GB")
        #expect(Format.memory(1000 << 20) == "1.0 GB")
    }

    @Test func temperatures() {
        #expect(Format.temperature(100, unit: .celsius) == "100°")
        #expect(Format.temperature(100, unit: .fahrenheit) == "212°")
    }

    @Test func durations() {
        #expect(Format.duration(59 * 60) == "59m")
        #expect(Format.duration(3 * 3600 + 120) == "3h 2m")
        #expect(Format.duration(50 * 3600) == "2d 2h")
    }
}

@Suite struct CounterTests {
    @Test func ratesNeedTwoReadingsAndSurviveResets() {
        var rate = CounterRate()
        #expect(rate.update(1000, at: 10) == 0)
        #expect(rate.update(3000, at: 12) == 1000)
        #expect(rate.update(50, at: 14) == 0)
        #expect(rate.update(150, at: 15) == 100)
    }

    @Test func cpuTicksWrap() {
        let old = CPUReader.Ticks(user: .max - 9, system: 0, idle: 0, nice: 0)
        let new = CPUReader.Ticks(user: 20, system: 20, idle: 45, nice: 5)
        let usage = CPUReader.usage(from: old, to: new)
        #expect(usage.user == 0.35)
        #expect(usage.system == 0.2)
    }
}

@Suite struct HistoryTests {
    @Test func liveRangeDropsOldSamples() {
        var history = MetricHistory()
        for second in 0..<600 { history.append(Double(second), at: epoch + Double(second)) }
        let points = history.points(in: .live, until: epoch + 599)
        #expect(points.first?.value == 419)
        #expect(points.last?.value == 599)
    }

    @Test func longRangesAverageEachMinute() {
        var history = MetricHistory()
        for second in 0..<180 { history.append(second < 60 ? 1 : 3, at: epoch + Double(second)) }
        let points = history.points(in: .hour, until: epoch + 180)
        #expect(points.map(\.value) == [1, 3, 3])
    }

    @Test func dayRangeIsBounded() {
        var history = MetricHistory()
        for minute in 0..<3000 { history.append(1, at: epoch + Double(minute) * 60) }
        #expect(history.points(in: .day, until: epoch + 3000 * 60).count <= 1441)
    }
}

@Suite struct AlertTests {
    private func snapshot(memoryUsed percent: UInt64) -> Snapshot {
        var snapshot = Snapshot()
        snapshot.memory = MemorySample(
            physical: 100, app: percent, wired: 0, compressed: 0, cached: 0, swapUsed: 0,
            pressure: nil, pressureLevel: .normal
        )
        return snapshot
    }

    private func snapshot(charge: Double, isOnMains: Bool) -> Snapshot {
        var snapshot = Snapshot()
        snapshot.battery = BatterySample(
            charge: charge, isCharging: isOnMains, isOnMains: isOnMains, timeRemaining: nil,
            health: nil, cycleCount: nil, power: nil
        )
        return snapshot
    }

    @Test func firesOncePerSustainedBreach() {
        let rule = AlertRule(metric: .memory, threshold: 90, sustainedSeconds: 10)
        var evaluator = AlertEvaluator()
        let timeline: [(Double, UInt64, Bool)] = [
            (0, 95, false), (5, 50, false), (10, 95, false), (15, 95, false), (20, 95, true),
            (30, 95, false), (31, 50, false), (32, 95, false), (42, 95, true),
        ]
        for (time, percent, fires) in timeline {
            let fired = evaluator.evaluate([rule], snapshot: snapshot(memoryUsed: percent), at: epoch + time)
            #expect(fired.isEmpty != fires, "at \(time)s")
        }
    }

    @Test func batteryFiresBelowThresholdOnlyWhenUnplugged() {
        let rule = AlertRule(metric: .battery, threshold: 20, sustainedSeconds: 0)
        var evaluator = AlertEvaluator()
        #expect(evaluator.evaluate([rule], snapshot: snapshot(charge: 0.1, isOnMains: true), at: epoch).isEmpty)
        #expect(evaluator.evaluate([rule], snapshot: snapshot(charge: 0.5, isOnMains: false), at: epoch).isEmpty)
        #expect(evaluator.evaluate([rule], snapshot: snapshot(charge: 0.1, isOnMains: false), at: epoch) == [rule])
    }

    @Test func disabledRulesStaySilent() {
        var rule = AlertRule(metric: .memory, sustainedSeconds: 0)
        rule.isEnabled = false
        var evaluator = AlertEvaluator()
        #expect(evaluator.evaluate([rule], snapshot: snapshot(memoryUsed: 99), at: epoch).isEmpty)
    }
}

@Suite struct ParsingTests {
    @Test func topUsesTheSecondSample() {
        let output = """
        Processes: 900 total
        PID    %CPU MEM    COMMAND
        1      0.0  10M    launchd
        Processes: 900 total
        PID    %CPU MEM    COMMAND
        246    50.0 715M-  WindowServer
        489    125.0 6672K+ Some Helper (GPU)
        12*    1.0  2G     thing
        """
        #expect(ProcessUsage.parse(topOutput: output) == [
            ProcessUsage(id: 246, name: "WindowServer", cpu: 0.5, memory: 715 << 20),
            ProcessUsage(id: 489, name: "Some Helper (GPU)", cpu: 1.25, memory: 6672 << 10),
            ProcessUsage(id: 12, name: "thing", cpu: 0.01, memory: 2 << 30),
        ])
        #expect(ProcessUsage.parse(topOutput: "").isEmpty)
    }

    @Test(arguments: [
        ("PMU tdie4", SensorGroup.processor), ("pACC MTR Temp Sensor1", .processor),
        ("GPU MTR Temp Sensor1", .graphics), ("NAND CH0 temp", .storage),
        ("gas gauge battery", .battery), ("PMU tdev2", .board), ("PMU tcal", nil), ("als-temp", nil),
    ])
    func sensorGroups(name: String, expected: SensorGroup?) {
        #expect(SensorGroup(sensorName: name) == expected)
    }
}
