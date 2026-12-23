import AppKit
import SwiftUI

/// The Command Line Tools lack the plug-in for the `@State` macro, so use the property wrapper directly.
typealias ViewState = SwiftUI.State

/// A palette checked for colour-blind separation and contrast. Assign the series colours in order.
enum Theme {
    static let first = adaptive(light: 0x257DE0, dark: 0x338CED)
    static let second = adaptive(light: 0xF47230, dark: 0xE76624)
    static let third = adaptive(light: 0x00B894, dark: 0x00A888)
    static let critical = adaptive(light: 0xDC3C3D, dark: 0xDC3C3D)
    static let track = Color.primary.opacity(0.1)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}
