import AppKit
import TidemarkCore

/// Resolves icon names to SF Symbols, or to Tidemark's own drawing where Apple has no suitable symbol.
enum MonitorIcon {
    static func image(named name: String, pointSize: Double) -> NSImage? {
        if name == Monitor.gpu.symbolName { return graphicsCard(pointSize: pointSize) }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium))
    }

    private static func graphicsCard(pointSize: Double) -> NSImage {
        let grid = NSSize(width: 23, height: 17)
        let scale = pointSize * 1.05 / grid.height
        let size = NSSize(width: grid.width * scale, height: grid.height * scale)
        let image = NSImage(size: size, flipped: false) { _ in
            let transform = NSAffineTransform()
            transform.scale(by: scale)
            transform.concat()
            NSColor.black.setStroke()

            let path = NSBezierPath()
            path.lineWidth = 1.6
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            // Mounting bracket
            path.move(to: NSPoint(x: 1, y: 16))
            path.line(to: NSPoint(x: 3, y: 16))
            path.line(to: NSPoint(x: 3, y: 1))
            // Board, fans, and edge connector
            path.appendRoundedRect(NSRect(x: 3, y: 4, width: 19, height: 10), xRadius: 1.8, yRadius: 1.8)
            for x in [8.4, 16.6] {
                path.appendOval(in: NSRect(x: x - 2.5, y: 6.5, width: 5, height: 5))
            }
            for x in [7.0, 10.0, 13.0] {
                path.move(to: NSPoint(x: x, y: 4))
                path.line(to: NSPoint(x: x, y: 1.6))
            }
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
