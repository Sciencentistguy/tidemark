import Foundation
import IOKit

enum Registry {
    static func forEachService(matching className: String, _ body: (io_registry_entry_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS
        else { return }
        forEachEntry(in: iterator, body)
    }

    static func forEachChild(ofPath path: String, plane: String, _ body: (io_registry_entry_t) -> Void) {
        let parent = IORegistryEntryFromPath(kIOMainPortDefault, path)
        guard parent != 0 else { return }
        defer { IOObjectRelease(parent) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(parent, plane, &iterator) == KERN_SUCCESS else { return }
        forEachEntry(in: iterator, body)
    }

    static func id(of entry: io_registry_entry_t) -> UInt64 {
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(entry, &id)
        return id
    }

    static func property<Value>(_ key: String, of entry: io_registry_entry_t, as type: Value.Type = Value.self) -> Value? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Value
    }

    static func ancestorProperty<Value>(_ key: String, of entry: io_registry_entry_t, as type: Value.Type = Value.self) -> Value? {
        IORegistryEntrySearchCFProperty(
            entry, kIOServicePlane, key as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        ) as? Value
    }

    private static func forEachEntry(in iterator: io_iterator_t, _ body: (io_registry_entry_t) -> Void) {
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            body(entry)
            IOObjectRelease(entry)
        }
    }
}

func sysctlValue<Value: BitwiseCopyable>(_ name: String, initial: Value) -> Value? {
    var value = initial
    var size = MemoryLayout<Value>.size
    return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
}
