import AppKit

/// Reports when a dropdown should close: on a click outside it, on Escape, or on a switch to another app.
///
/// A transient popover closes whenever any app activates. Steam passes activation between two of its own processes each
/// time the menu bar is clicked, which would close the dropdown as soon as it opened.
@MainActor
final class DropdownDismissal {
    private static let escapeKeyCode: UInt16 = 53
    private static let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

    private var monitors: [Any] = []
    private var menuBarOwner: NSKeyValueObservation?

    init(of window: NSWindow?, dismiss: @escaping @MainActor () -> Void) {
        let outside = NSEvent.addGlobalMonitorForEvents(matching: Self.clicks) { _ in
            MainActor.assumeIsolated { dismiss() }
        }
        let inside = NSEvent.addLocalMonitorForEvents(matching: Self.clicks.union(.keyDown)) { [weak window] event in
            let isEscape = event.type == .keyDown && event.keyCode == Self.escapeKeyCode
            let isOutsideClick = event.type != .keyDown && event.window !== window
            if isEscape || isOutsideClick { MainActor.assumeIsolated { dismiss() } }
            return isEscape ? nil : event
        }
        monitors = [outside, inside].compactMap(\.self)

        // Steam's helper process never owns the menu bar, so this changes only when the user really switches app.
        let owner = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
        menuBarOwner = NSWorkspace.shared.observe(\.menuBarOwningApplication) { _, _ in
            Task { @MainActor in
                if NSWorkspace.shared.menuBarOwningApplication?.processIdentifier != owner { dismiss() }
            }
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        menuBarOwner = nil
    }
}
