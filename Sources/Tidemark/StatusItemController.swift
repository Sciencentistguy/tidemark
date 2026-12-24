import AppKit
import SwiftUI
import TidemarkCore

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let monitor: Monitor
    private let store: MonitorStore
    private let preferences: Preferences
    private let openSettings: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var popover: NSPopover?
    private var dismissal: DropdownDismissal?
    private var lastClosed: TimeInterval = 0
    private var clockTask: Task<Void, Never>?
    private var displayed: StatusItemContent?

    init(monitor: Monitor, store: MonitorStore, preferences: Preferences, openSettings: @escaping () -> Void) {
        self.monitor = monitor
        self.store = store
        self.preferences = preferences
        self.openSettings = openSettings
        super.init()
        item.autosaveName = autosaveName
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        // The press that dismisses an open dropdown must also be the one handled here. Acting on release would reopen it.
        item.button?.sendAction(on: .leftMouseDown)
        if monitor == .clock { startClock() }
    }

    private var autosaveName: String { "tidemark.\(monitor.rawValue)" }

    func remove() {
        clockTask?.cancel()
        popover?.close()

        // macOS forgets where the user dragged an item once it is removed, so put that back for next time.
        let positionKey = "NSStatusItem Preferred Position \(autosaveName)"
        let position = UserDefaults.standard.object(forKey: positionKey)
        NSStatusBar.system.removeStatusItem(item)
        if let position { UserDefaults.standard.set(position, forKey: positionKey) }
    }

    func refresh() {
        // Redrawing an item costs far more than sampling it, so only do it when someone could see a difference.
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { return }
        let label = StatusItemContent.accessibilityLabel(for: monitor, store: store, settings: preferences.settings)
        if label != item.button?.accessibilityLabel() { item.button?.setAccessibilityLabel(label) }
        let content = StatusItemContent(monitor: monitor, store: store, settings: preferences.settings)
        guard content != displayed else { return }
        displayed = content
        item.button?.image = content.image()
    }

    @objc private func togglePopover() {
        if let popover {
            popover.close()
            return
        }
        // Without a closing animation, the dropdown is already gone by the time the press that dismissed it arrives.
        guard ProcessInfo.processInfo.systemUptime - lastClosed > 0.2, let button = item.button else { return }
        store.openMonitor = monitor

        let view = MonitorPanel(monitor: monitor, store: store, preferences: preferences) { [weak self] in
            self?.popover?.close()
            self?.openSettings()
        }
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.contentViewController = controller
        popover.behavior = .applicationDefined
        popover.animates = preferences.settings.animatesDropdowns
        popover.delegate = self
        self.popover = popover
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let window = popover.contentViewController?.view.window
        window?.makeKey()
        dismissal = DropdownDismissal(of: window) { [weak popover] in popover?.close() }
    }

    func popoverWillClose(_ notification: Notification) {
        dismissal?.stop()
        dismissal = nil
    }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
        lastClosed = ProcessInfo.processInfo.systemUptime
        // Another item's dropdown may already have opened.
        if store.openMonitor == monitor { store.openMonitor = nil }
    }

    /// Ticks on the second, independently of the sampling interval.
    private func startClock() {
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                let now = Date.now.timeIntervalSince1970
                try? await Task.sleep(for: .seconds(now.rounded(.up) - now + 0.01), tolerance: .milliseconds(20))
                self?.refresh()
            }
        }
    }
}
