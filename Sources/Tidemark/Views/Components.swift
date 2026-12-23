import SwiftUI
import TidemarkCore

struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
    }
}

struct ValueRow: View {
    let label: String
    let value: String
    var color: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let color { Circle().fill(color).frame(width: 7, height: 7) }
            Text(label).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}

struct Meter: View {
    struct Segment {
        let fraction: Double
        let color: Color
    }

    let segments: [Segment]

    init(_ fraction: Double, color: Color = Theme.first) {
        segments = [Segment(fraction: fraction, color: color)]
    }

    init(segments: [Segment]) {
        self.segments = segments
    }

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(segments.indices, id: \.self) { index in
                    Rectangle()
                        .fill(segments[index].color)
                        .frame(width: geometry.size.width * min(max(segments[index].fraction, 0), 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.track)
            .clipShape(.rect(cornerRadius: 3))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct CoreBars: View {
    let cores: [CPUSample.Core]

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(cores) { core in
                VStack(spacing: 3) {
                    GeometryReader { geometry in
                        Rectangle()
                            .fill(Theme.first)
                            .frame(height: max(geometry.size.height * core.usage, 1))
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .background(Theme.track)
                    .clipShape(.rect(cornerRadius: 3))
                    .frame(height: 36)
                    Text(core.kind.rawValue).font(.caption2).foregroundStyle(.secondary)
                }
                .help("Core \(core.id + 1): \(Format.percent(core.usage))")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Core \(core.id + 1)")
                .accessibilityValue(Format.percent(core.usage))
            }
        }
    }
}

struct ProcessList: View {
    let processes: [ProcessUsage]
    let value: (ProcessUsage) -> String

    var body: some View {
        PanelSection(title: "Top processes") {
            // Reserve the rows, so that the dropdown does not resize when they arrive.
            ForEach(0..<5, id: \.self) { index in
                if index < processes.count {
                    ValueRow(label: processes[index].name, value: value(processes[index]))
                } else {
                    ValueRow(label: processes.isEmpty && index == 0 ? "Measuring…" : " ", value: "")
                }
            }
        }
    }
}
