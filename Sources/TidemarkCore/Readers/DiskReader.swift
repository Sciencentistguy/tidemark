import Foundation

struct DiskReader {
    private var readRate = CounterRate()
    private var writeRate = CounterRate()

    mutating func read(at time: TimeInterval) -> DiskSample {
        let totals = readTotals()
        return DiskSample(
            readRate: readRate.update(totals.read, at: time),
            writeRate: writeRate.update(totals.written, at: time),
            volumes: readVolumes()
        )
    }

    private func readTotals() -> (read: UInt64, written: UInt64) {
        var totals: (read: UInt64, written: UInt64) = (0, 0)
        Registry.forEachService(matching: "IOBlockStorageDriver") { entry in
            // Disk images are backed by a physical disk, so counting them would double their traffic.
            let transport = Registry.ancestorProperty("Protocol Characteristics", of: entry, as: [String: Any].self)
            guard transport?["Physical Interconnect"] as? String != "Virtual Interface",
                  let statistics = Registry.property("Statistics", of: entry, as: [String: Any].self)
            else { return }
            totals.read += (statistics["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            totals.written += (statistics["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return totals
    }

    private func readVolumes() -> [DiskSample.Volume] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsLocalKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes
        ) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys),
                  values.volumeIsLocal == true,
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
