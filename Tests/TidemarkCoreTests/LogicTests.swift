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

    @Test func rateHoldsBetweenCloseReadings() {
        var rate = CounterRate()
        _ = rate.update(0, at: 10)
        #expect(rate.update(200, at: 12) == 100)
        #expect(rate.update(5000, at: 12.1) == 100)
        #expect(rate.update(400, at: 14) == 100)
    }

    @Test func detailsRefreshAlwaysWhenOpenAndOccasionallyWhenClosed() {
        var schedule = DetailSchedule()
        let readings: [(TimeInterval, isOpen: Bool, isDue: Bool)] = [
            (100, false, true), (102, false, false), (104, true, true), (133, false, false), (134, false, true),
        ]
        for (time, isOpen, expected) in readings {
            let isDue = schedule.isDue(at: time, isOpen: isOpen)
            #expect(isDue == expected, "at \(time)s")
        }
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

@Suite struct NetworkTests {
    @Test(arguments: [
        ("en0", true, true), ("pdp_ip0", true, true), ("bridge0", false, true), ("utun3", false, false), ("lo0", false, false),
    ])
    func interfaceKinds(name: String, isHardware: Bool, isListed: Bool) {
        #expect(NetworkReader.isHardware(name) == isHardware)
        #expect(NetworkReader.isListed(name) == isListed)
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
