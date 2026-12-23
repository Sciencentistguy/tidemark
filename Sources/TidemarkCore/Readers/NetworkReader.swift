import Foundation
import SystemConfiguration

struct NetworkReader {
    private struct Rates {
        var download = CounterRate()
        var upload = CounterRate()
    }

    private var rates: [String: Rates] = [:]
    private var displayNames: [String: String] = [:]
    private var addresses: [String: [String]] = [:]
    private var primary: String?
    private var schedule = DetailSchedule()

    mutating func read(at time: TimeInterval, isOpen: Bool) -> NetworkSample {
        let counters = readCounters()
        // Looking up names is slow, so only do it when an interface appears.
        if counters.keys.contains(where: { rates[$0] == nil }) { displayNames = readDisplayNames() }
        let current = counters.map { name, counters in
            let download = rates[name, default: Rates()].download.update(counters.received, at: time)
            let upload = rates[name, default: Rates()].upload.update(counters.sent, at: time)
            return (name: name, counters: counters, download: download, upload: upload)
        }

        // Traffic on an interface with no known address means that it has just connected.
        let hasNewConnection = current.contains { $0.download + $0.upload > 0 && addresses[$0.name] == nil }
        if schedule.isDue(at: time, isOpen: isOpen || hasNewConnection) {
            addresses = readAddresses()
            primary = readPrimaryInterface()
        }

        let interfaces = current.compactMap { name, counters, download, upload -> NetworkSample.Interface? in
            guard let addresses = addresses[name] else { return nil }
            return NetworkSample.Interface(
                id: name, name: displayNames[name] ?? name, addresses: addresses, isPrimary: name == primary,
                downloadRate: download, uploadRate: upload, received: counters.received, sent: counters.sent
            )
        }
        return NetworkSample(interfaces: interfaces.sorted { ($0.isPrimary ? 0 : 1, $0.id) < ($1.isPrimary ? 0 : 1, $1.id) })
    }

    /// Tunnels and bridges are left out, since their traffic also crosses a hardware interface.
    static func isHardware(_ name: String) -> Bool {
        name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }

    private func readCounters() -> [String: (received: UInt64, sent: UInt64)] {
        var query = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, UInt32(query.count), nil, &size, nil, 0) == 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, UInt32(query.count), &buffer, &size, nil, 0) == 0 else { return [:] }

        var counters: [String: (received: UInt64, sent: UInt64)] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + 4 <= size {
                let length = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard length > 0 else { break }
                defer { offset += length }
                guard bytes[offset + 3] == UInt8(RTM_IFINFO2),
                      offset + MemoryLayout<if_msghdr2>.size <= size
                else { continue }
                let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var nameBuffer = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard if_indextoname(UInt32(message.ifm_index), &nameBuffer) != nil else { continue }
                let name = String(cString: nameBuffer)
                guard Self.isHardware(name) else { continue }
                counters[name] = (message.ifm_data.ifi_ibytes, message.ifm_data.ifi_obytes)
            }
        }
        return counters
    }

    private func readAddresses() -> [String: [String]] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [:] }
        defer { freeifaddrs(list) }

        var addresses: [String: [String]] = [:]
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let interface = entry?.pointee, let address = interface.ifa_addr,
                  [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family))
            else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST
            ) == 0 else { continue }
            let text = String(cString: host)
            guard !text.hasPrefix("fe80:") else { continue }
            addresses[String(cString: interface.ifa_name), default: []].append(text)
        }
        return addresses
    }

    private func readDisplayNames() -> [String: String] {
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        return interfaces.reduce(into: [:]) { names, interface in
            guard let identifier = SCNetworkInterfaceGetBSDName(interface) else { return }
            names[identifier as String] = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?
        }
    }

    private func readPrimaryInterface() -> String? {
        let state = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        return state?["PrimaryInterface"] as? String
    }
}
