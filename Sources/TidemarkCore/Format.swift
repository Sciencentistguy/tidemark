import Foundation

public enum TemperatureUnit: String, CaseIterable, Codable, Sendable {
    case celsius = "Celsius", fahrenheit = "Fahrenheit"
}

public enum Format {
    public static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    public static func temperature(_ celsius: Double, unit: TemperatureUnit) -> String {
        let value = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        return "\(Int(value.rounded()))°"
    }

    public static func memory(_ bytes: UInt64) -> String {
        scaled(Double(bytes), base: 1024, units: ["B", "KB", "MB", "GB", "TB"])
    }

    public static func storage(_ bytes: Int64) -> String {
        scaled(Double(bytes), base: 1000, units: ["B", "KB", "MB", "GB", "TB", "PB"])
    }

    public static func rate(_ bytesPerSecond: Double, inBits: Bool = false) -> String {
        inBits
            ? scaled(bytesPerSecond * 8, base: 1000, units: ["b/s", "Kb/s", "Mb/s", "Gb/s", "Tb/s"])
            : scaled(bytesPerSecond, base: 1000, units: ["B/s", "KB/s", "MB/s", "GB/s", "TB/s"])
    }

    public static func watts(_ watts: Double) -> String {
        String(format: "%.1f W", watts)
    }

    public static func duration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        let (days, hours) = (minutes / 1440, minutes / 60 % 24)
        if days > 0 { return "\(days)d \(hours)h" }
        return hours > 0 ? "\(hours)h \(minutes % 60)m" : "\(minutes)m"
    }

    private static func scaled(_ value: Double, base: Double, units: [String]) -> String {
        var value = max(value, 0)
        var index = 0
        // 999.5 would otherwise round up to a four-digit figure.
        while value >= min(base, 999.5), index < units.count - 1 {
            value /= base
            index += 1
        }
        let digits = index > 0 && value < 9.95 ? 1 : 0
        return String(format: "%.\(digits)f %@", value, units[index])
    }
}
