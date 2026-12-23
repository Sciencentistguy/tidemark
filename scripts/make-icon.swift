// Draws the app icon: a tide rising past the marks on a gauge.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let output = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func wave(baseline: Double, amplitude: Double, phase: Double, in rect: NSRect) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: rect.minX, y: rect.minY))
    for step in 0...100 {
        let progress = Double(step) / 100
        let y = baseline + amplitude * sin(progress * 2 * .pi + phase)
        path.line(to: NSPoint(x: rect.minX + rect.width * progress, y: y))
    }
    path.line(to: NSPoint(x: rect.maxX, y: rect.minY))
    path.close()
    return path
}

func drawIcon() {
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185).addClip()
    NSGradient(starting: NSColor(srgbRed: 0.98, green: 0.95, blue: 0.88, alpha: 1),
               ending: NSColor(srgbRed: 0.99, green: 0.80, blue: 0.62, alpha: 1))!.draw(in: tile, angle: -90)

    NSColor(srgbRed: 0.10, green: 0.20, blue: 0.34, alpha: 1).setFill()
    for index in 0..<9 {
        let width = index.isMultiple(of: 2) ? 210.0 : 120.0
        let mark = NSRect(x: 190, y: 190 + Double(index) * 78, width: width, height: 26)
        NSBezierPath(roundedRect: mark, xRadius: 13, yRadius: 13).fill()
    }
    NSColor(srgbRed: 0.00, green: 0.66, blue: 0.62, alpha: 0.75).setFill()
    wave(baseline: 520, amplitude: 62, phase: 0.6, in: tile).fill()
    NSColor(srgbRed: 0.05, green: 0.36, blue: 0.62, alpha: 0.88).setFill()
    wave(baseline: 400, amplitude: 56, phase: 3.4, in: tile).fill()
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: Double(pixels) / 1024)
        transform.concat()
        drawIcon()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: output.appending(path: "icon_\(points)x\(points)\(suffix).png"))
    }
}
