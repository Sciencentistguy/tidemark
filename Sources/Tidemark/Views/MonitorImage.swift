import SwiftUI
import TidemarkCore

struct MonitorImage: View {
    let monitor: Monitor

    var body: some View {
        if let image = MonitorIcon.image(named: monitor.symbolName, pointSize: 13) {
            Image(nsImage: image).renderingMode(.template).accessibilityHidden(true)
        }
    }
}
