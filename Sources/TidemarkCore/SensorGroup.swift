public enum SensorGroup: String, CaseIterable, Sendable {
    case processor = "Processor"
    case graphics = "Graphics"
    case storage = "Storage"
    case battery = "Battery"
    case board = "Board"

    /// Maps a hardware sensor's name to a group, or `nil` for calibration and ambient light sensors.
    public init?(sensorName: String) {
        let name = sensorName.lowercased()
        if name.contains("tcal") || name.contains("als") { return nil }
        self = if name.contains("gpu") {
            .graphics
        } else if name.contains("tdie") || name.contains("acc") || name.contains("soc") {
            .processor
        } else if name.contains("nand") {
            .storage
        } else if name.contains("battery") {
            .battery
        } else {
            .board
        }
    }
}
