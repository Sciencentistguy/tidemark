import Foundation

/// Owns the readers, which keep the previous counters they need to calculate rates.
public actor SystemSampler {
    private var cpu = CPUReader()
    private let gpu = GPUReader()
    private let memory = MemoryReader()
    private var disk = DiskReader()
    private var network = NetworkReader()
    private let sensors = SensorReader()
    private let battery = BatteryReader()

    public init() {}

    public func sample(_ monitors: Set<Monitor>) -> Snapshot {
        let time = ProcessInfo.processInfo.systemUptime
        var snapshot = Snapshot()
        if monitors.contains(.cpu) { snapshot.cpu = cpu.read() }
        if monitors.contains(.gpu) { snapshot.gpu = gpu.read() }
        if monitors.contains(.memory) { snapshot.memory = memory.read() }
        if monitors.contains(.disk) { snapshot.disk = disk.read(at: time) }
        if monitors.contains(.network) { snapshot.network = network.read(at: time) }
        if monitors.contains(.sensors) { snapshot.sensors = sensors.read() }
        if monitors.contains(.battery) { snapshot.battery = battery.read() }
        return snapshot
    }
}
