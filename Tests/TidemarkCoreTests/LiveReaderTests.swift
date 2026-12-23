import Foundation
import Testing
@testable import TidemarkCore

/// Reads the real hardware, asserting only what must hold on any Mac.
@Suite struct LiveReaderTests {
    @Test func samplesArePlausible() async throws {
        let sampler = SystemSampler()
        _ = await sampler.sample(Set(Monitor.allCases))
        try await Task.sleep(for: .milliseconds(500))
        let snapshot = await sampler.sample(Set(Monitor.allCases))

        let cpu = try #require(snapshot.cpu)
        #expect(cpu.cores.count == ProcessInfo.processInfo.processorCount)
        #expect((0...1.0001).contains(cpu.total))
        #expect(cpu.uptime > 0)

        let memory = try #require(snapshot.memory)
        #expect(memory.used > 0 && memory.used <= memory.physical)
        #expect((0...1).contains(try #require(memory.pressure)))

        let startup = try #require(snapshot.disk?.volumes.first { $0.id == "/" })
        #expect((0...1).contains(startup.usedFraction))
        if let battery = snapshot.battery { #expect((0...1).contains(battery.charge)) }
    }

    @Test func cpuSampleHoldsBetweenCloseReadings() async throws {
        let sampler = SystemSampler()
        _ = await sampler.sample([.cpu])
        try await Task.sleep(for: .milliseconds(400))
        let first = try #require(await sampler.sample([.cpu]).cpu)
        let second = try #require(await sampler.sample([.cpu]).cpu)
        #expect(first.total == second.total)
    }

    @Test func closedMonitorsKeepTheirDetails() async {
        let sampler = SystemSampler()
        let monitors: Set<Monitor> = [.sensors, .network, .disk, .battery]
        let first = await sampler.sample(monitors)
        let second = await sampler.sample(monitors)
        #expect(second.sensors?.temperatures.map(\.group) == first.sensors?.temperatures.map(\.group))
        #expect(second.sensors?.fans.count == first.sensors?.fans.count)
        #expect(second.network?.interfaces.map(\.addresses) == first.network?.interfaces.map(\.addresses))
        #expect(second.disk?.volumes.map(\.id) == first.disk?.volumes.map(\.id))
        #expect(second.battery?.health == first.battery?.health)
    }

    @Test func onlyRequestedMonitorsAreSampled() async {
        let snapshot = await SystemSampler().sample([.memory])
        #expect(snapshot.memory != nil)
        #expect(snapshot.disk == nil && snapshot.network == nil && snapshot.sensors == nil)
    }

    @Test func busiestProcessesAreSorted() async throws {
        let processes = try await ProcessUsage.busiest(by: .memory, count: 5)
        #expect(processes.count == 5)
        #expect(processes.map(\.memory) == processes.map(\.memory).sorted(by: >))
    }
}
