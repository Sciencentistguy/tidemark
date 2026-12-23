import Foundation

public struct CPUSample: Sendable {
    public enum CoreKind: String, Sendable { case efficiency = "E", performance = "P", unknown = "" }

    public struct Core: Sendable, Identifiable {
        public let id: Int
        public let kind: CoreKind
        public let usage: Double
    }

    /// Fractions of total capacity, from 0 to 1.
    public let user: Double
    public let system: Double
    public let cores: [Core]
    public let loadAverages: [Double]
    public let uptime: TimeInterval

    public var total: Double { user + system }
}

public struct GPUSample: Sendable {
    public let usage: Double
    public let renderer: Double?
    public let tiler: Double?
    public let memoryInUse: UInt64?
}

public struct MemorySample: Sendable {
    public enum PressureLevel: String, Sendable { case normal = "Normal", warning = "Warning", critical = "Critical" }

    public let physical: UInt64
    public let app: UInt64
    public let wired: UInt64
    public let compressed: UInt64
    public let cached: UInt64
    public let swapUsed: UInt64
    /// The share of memory that the kernel could not readily reclaim, from 0 to 1.
    public let pressure: Double?
    public let pressureLevel: PressureLevel

    public var used: UInt64 { min(app + wired + compressed, physical) }
    public var usedFraction: Double { physical == 0 ? 0 : Double(used) / Double(physical) }
    public var free: UInt64 { physical - min(used + cached, physical) }
}

public struct DiskSample: Sendable {
    public struct Volume: Sendable, Identifiable {
        public let id: String
        public let name: String
        public let capacity: Int64
        public let available: Int64

        public var usedFraction: Double {
            capacity == 0 ? 0 : 1 - Double(available) / Double(capacity)
        }
    }

    public let readRate: Double
    public let writeRate: Double
    public let volumes: [Volume]
}

public struct NetworkSample: Sendable {
    public struct Interface: Sendable, Identifiable {
        public let id: String
        public let name: String
        public let addresses: [String]
        public let isPrimary: Bool
        public let downloadRate: Double
        public let uploadRate: Double
        public let received: UInt64
        public let sent: UInt64
    }

    /// The interfaces that have an address, starting with the primary one.
    public let interfaces: [Interface]
    /// Totals across all hardware, including interfaces that only have an address through a bridge.
    public let downloadRate: Double
    public let uploadRate: Double
}

public struct SensorSample: Sendable {
    public struct Temperature: Sendable, Identifiable {
        public let group: SensorGroup
        public let average: Double
        public let maximum: Double
        public var id: SensorGroup { group }
    }

    public struct Fan: Sendable, Identifiable {
        public let id: Int
        public let speed: Double
        public let maximum: Double
    }

    public let temperatures: [Temperature]
    public let fans: [Fan]
    public let systemPower: Double?

    /// The processor's hottest reading, or the hottest of any group if it has none.
    public var headlineTemperature: Double? {
        temperatures.first { $0.group == .processor }?.maximum ?? temperatures.map(\.maximum).max()
    }
}

public struct BatterySample: Sendable {
    public let charge: Double
    public let isCharging: Bool
    public let isOnMains: Bool
    public let timeRemaining: TimeInterval?
    public let health: Double?
    public let cycleCount: Int?
    /// Positive while charging, and negative while discharging.
    public let power: Double?
}

public struct Snapshot: Sendable {
    public var cpu: CPUSample?
    public var gpu: GPUSample?
    public var memory: MemorySample?
    public var disk: DiskSample?
    public var network: NetworkSample?
    public var sensors: SensorSample?
    public var battery: BatterySample?

    public init() {}

    /// Replaces the samples that `other` contains, and keeps the rest.
    public mutating func merge(_ other: Snapshot) {
        cpu = other.cpu ?? cpu
        gpu = other.gpu ?? gpu
        memory = other.memory ?? memory
        disk = other.disk ?? disk
        network = other.network ?? network
        sensors = other.sensors ?? sensors
        battery = other.battery ?? battery
    }
}
