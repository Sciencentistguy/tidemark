public enum Monitor: String, CaseIterable, Codable, CodingKeyRepresentable, Identifiable, Sendable {
    case cpu, gpu, memory, disk, network, sensors, battery, clock

    public var id: Self { self }

    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        case .disk: "Disks"
        case .network: "Network"
        case .sensors: "Sensors"
        case .battery: "Battery"
        case .clock: "Clock"
        }
    }

    public var symbolName: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "tidemark.graphicscard"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "network"
        case .sensors: "thermometer.medium"
        case .battery: "battery.75percent"
        case .clock: "clock"
        }
    }

    public var supportsGraph: Bool { self != .battery && self != .clock }
}
