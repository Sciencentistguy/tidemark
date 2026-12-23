import Foundation

public struct ProcessUsage: Equatable, Identifiable, Sendable {
    public enum Order: String, Sendable { case cpu, memory = "mem" }

    public let id: Int32
    public let name: String
    /// A fraction of one core, so it can exceed 1.
    public let cpu: Double
    public let memory: UInt64

    /// Uses `top`, which is setuid, because libproc only reveals the current user's processes.
    /// Takes about a second: `top` needs two samples to measure CPU usage.
    @concurrent
    public static func busiest(by order: Order, count: Int) async throws -> [ProcessUsage] {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/top")
        process.arguments = [
            "-l", "2", "-s", "1", "-n", String(count), "-o", order.rawValue, "-stats", "pid,cpu,mem,command",
        ]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return parse(topOutput: String(decoding: data, as: UTF8.self))
    }

    static func parse(topOutput: String) -> [ProcessUsage] {
        let lines = topOutput.split(separator: "\n")
        guard let header = lines.lastIndex(where: { $0.hasPrefix("PID") }) else { return [] }
        return lines[(header + 1)...].compactMap(parse(line:))
    }

    private static func parse(line: Substring) -> ProcessUsage? {
        let fields = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
        guard fields.count == 4,
              let pid = Int32(fields[0].prefix(while: \.isNumber)),
              let cpu = Double(fields[1]),
              let memory = parse(size: fields[2])
        else { return nil }
        let name = fields[3].trimmingCharacters(in: .whitespaces)
        return ProcessUsage(id: pid, name: name, cpu: cpu / 100, memory: memory)
    }

    /// Parses sizes such as `715M-`, where the trailing sign shows the direction of change.
    private static func parse(size: Substring) -> UInt64? {
        let digits = size.prefix(while: \.isNumber)
        guard let value = UInt64(digits) else { return nil }
        let shift: UInt64 = switch size.dropFirst(digits.count).first {
        case "K": 10
        case "M": 20
        case "G": 30
        case "T": 40
        default: 0
        }
        return value << shift
    }
}
