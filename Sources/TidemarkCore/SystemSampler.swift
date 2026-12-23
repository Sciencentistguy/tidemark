import Foundation

/// Owns the readers, which keep the previous counters they need to calculate rates.
public actor SystemSampler {
    private var cpu = CPUReader()
    private let gpu = GPUReader()
    private let memory = MemoryReader()
    private var disk = DiskReader()
    private var network = NetworkReader()
    private var sensors = SensorReader()
    private var battery = BatteryReader()

    public init() {}

    /// Reads what the menu bar shows for each monitor, and everything for the one whose dropdown is open.
    public func sample(_ monitors: Set<Monitor>, open: Monitor? = nil) -> Snapshot {
        let time = ProcessInfo.processInfo.systemUptime
        var snapshot = Snapshot()
        if monitors.contains(.cpu) { snapshot.cpu = cpu.read(at: time) }
        if monitors.contains(.gpu) { snapshot.gpu = gpu.read() }
        if monitors.contains(.memory) { snapshot.memory = memory.read() }
        if monitors.contains(.disk) { snapshot.disk = disk.read(at: time, isOpen: open == .disk) }
        if monitors.contains(.network) { snapshot.network = network.read(at: time, isOpen: open == .network) }
        if monitors.contains(.sensors) { snapshot.sensors = sensors.read(at: time, isOpen: open == .sensors) }
        if monitors.contains(.battery) { snapshot.battery = battery.read(at: time, isOpen: open == .battery) }
        return snapshot
    }
}
