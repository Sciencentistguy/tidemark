import Foundation
import IOKit

struct DiskReader {
    private var readRate = CounterRate()
    private var writeRate = CounterRate()
    private var schedule = DetailSchedule()
    private var volumes: [DiskSample.Volume] = []
    private var isDiskImage: [UInt64: Bool] = [:]

    mutating func read(at time: TimeInterval, isOpen: Bool) -> DiskSample {
        if schedule.isDue(at: time, isOpen: isOpen) { volumes = readVolumes() }
        let totals = readTotals()
        return DiskSample(
            readRate: readRate.update(totals.read, at: time),
            writeRate: writeRate.update(totals.written, at: time),
            volumes: volumes
        )
    }

    private mutating func readTotals() -> (read: UInt64, written: UInt64) {
        var totals: (read: UInt64, written: UInt64) = (0, 0)
        Registry.forEachService(matching: "IOBlockStorageDriver") { entry in
            // Disk images are backed by a physical disk, so counting them would double their traffic.
            let id = Registry.id(of: entry)
            let isImage = isDiskImage[id] ?? Self.isBackedByDiskImage(entry)
            isDiskImage[id] = isImage
            guard !isImage,
                  let statistics = Registry.property("Statistics", of: entry, as: [String: Any].self)
            else { return }
            totals.read += (statistics["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            totals.written += (statistics["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return totals
    }

    private static func isBackedByDiskImage(_ entry: io_registry_entry_t) -> Bool {
        let transport = Registry.ancestorProperty("Protocol Characteristics", of: entry, as: [String: Any].self)
        return transport?["Physical Interconnect"] as? String == "Virtual Interface"
    }

    /// Uses the kernel's mount table, because asking about a network volume can block until its server responds.
    private static func localVolumes() -> [URL] {
        var mounts: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&mounts, MNT_NOWAIT)
        guard count > 0, let mounts else { return [] }
        defer { free(mounts) }
        return UnsafeBufferPointer(start: mounts, count: Int(count)).compactMap { mount in
            let flags = Int32(bitPattern: mount.f_flags)
            guard flags & MNT_LOCAL != 0, flags & MNT_DONTBROWSE == 0 else { return nil }
            let path = withUnsafeBytes(of: mount.f_mntonname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return URL(filePath: path, directoryHint: .isDirectory)
        }
    }

    private func readVolumes() -> [DiskSample.Volume] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        return Self.localVolumes().compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys),
                  let capacity = values.volumeTotalCapacity, capacity > 0
            else { return nil }
            // The "important usage" figure includes purgeable space, but is zero on some file systems.
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            let available = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
            return DiskSample.Volume(
                id: url.path(percentEncoded: false),
                name: values.volumeName ?? url.lastPathComponent,
                capacity: Int64(capacity),
                available: available
            )
        }
    }
}
