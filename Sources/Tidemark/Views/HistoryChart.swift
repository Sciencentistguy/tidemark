import SwiftUI
import TidemarkCore

struct ChartSeries: Identifiable {
    let name: String
    let color: Color
    let points: [MetricHistory.Point]
    var id: String { name }
}

struct HistoryChart: View {
    let series: [ChartSeries]
    let range: HistoryRange
    let end: Date
    /// The top of the scale, or `nil` to fit the data.
    var maximum: Double?
    let format: (Double) -> String

    @ViewState private var hoverX: Double?

    private var top: Double {
        maximum ?? max((series.flatMap(\.points).map(\.value).max() ?? 0) * 1.15, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            GeometryReader { geometry in
                Canvas { context, size in
                    drawGrid(in: context, size: size)
                    for line in series { draw(line, in: context, size: size) }
                    if let hoverX { drawCrosshair(at: hoverX, in: context, size: size) }
                }
                .onContinuousHover { phase in
                    hoverX = if case let .active(location) = phase {
                        min(max(location.x, 0), geometry.size.width)
                    } else {
                        nil
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let hoverX { tooltip(at: hoverX, width: geometry.size.width) }
                }
            }
            .frame(height: 72)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("History, last \(range.rawValue)")
        .accessibilityValue(series.compactMap { line in
            line.points.last.map { "\(line.name) \(format($0.value))" }
        }.joined(separator: ", "))
    }

    private var header: some View {
        HStack(spacing: 10) {
            if series.count > 1 {
                ForEach(series) { LegendLabel(name: $0.name, color: $0.color) }
            }
            Spacer()
            Text(format(top))
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }

    private func position(of point: MetricHistory.Point, in size: CGSize) -> CGPoint {
        let age = end.timeIntervalSince(point.date) / range.duration
        // Keep the two-point line inside the plot at both extremes.
        let height = size.height - 2
        return CGPoint(x: size.width * (1 - age), y: 1 + height * (1 - min(point.value / top, 1)))
    }

    private func drawGrid(in context: GraphicsContext, size: CGSize) {
        for fraction in [0, 0.5, 1] {
            var path = Path()
            let y = min(max(size.height * fraction, 0.5), size.height - 0.5)
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(.primary.opacity(0.1)), lineWidth: 1)
        }
    }

    private func draw(_ line: ChartSeries, in context: GraphicsContext, size: CGSize) {
        for segment in segments(of: line.points) {
            let positions = segment.map { position(of: $0, in: size) }
            guard let first = positions.first, let last = positions.last else { continue }
            if positions.count == 1 {
                let dot = CGRect(x: first.x - 1, y: first.y - 1, width: 2, height: 2)
                context.fill(Path(ellipseIn: dot), with: .color(line.color))
                continue
            }
            var path = Path()
            path.addLines(positions)
            if series.count == 1 {
                var area = path
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
                context.fill(area, with: .color(line.color.opacity(0.15)))
            }
            context.stroke(path, with: .color(line.color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    /// Splits the line where sampling stopped, rather than drawing across the gap.
    private func segments(of points: [MetricHistory.Point]) -> [[MetricHistory.Point]] {
        points.reduce(into: []) { segments, point in
            if let previous = segments.last?.last, point.date.timeIntervalSince(previous.date) <= range.maximumGap {
                segments[segments.count - 1].append(point)
            } else {
                segments.append([point])
            }
        }
    }

    private func nearestPoint(in line: ChartSeries, toX x: Double, width: Double) -> MetricHistory.Point? {
        let target = end - range.duration * (1 - x / width)
        let nearest = line.points.min {
            abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target))
        }
        return nearest.flatMap { abs($0.date.timeIntervalSince(target)) <= range.maximumGap ? $0 : nil }
    }

    private func drawCrosshair(at x: Double, in context: GraphicsContext, size: CGSize) {
        let points = series.compactMap { line in
            nearestPoint(in: line, toX: x, width: size.width).map { (line.color, position(of: $0, in: size)) }
        }
        guard let crosshair = points.first?.1.x else { return }
        var path = Path()
        path.move(to: CGPoint(x: crosshair, y: 0))
        path.addLine(to: CGPoint(x: crosshair, y: size.height))
        context.stroke(path, with: .color(.secondary), lineWidth: 1)
        for (color, center) in points {
            let marker = Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8))
            context.fill(marker, with: .color(color))
            context.stroke(marker, with: .color(Color(nsColor: .windowBackgroundColor)), lineWidth: 2)
        }
    }

    @ViewBuilder
    private func tooltip(at x: Double, width: Double) -> some View {
        let values = series.compactMap { line in
            nearestPoint(in: line, toX: x, width: width).map { (line, $0) }
        }
        if let date = values.first?.1.date {
            VStack(alignment: .leading, spacing: 2) {
                Text(date, format: range == .live ? .dateTime.hour().minute().second() : .dateTime.hour().minute())
                    .foregroundStyle(.secondary)
                ForEach(values, id: \.0.id) { line, point in
                    HStack(spacing: 4) {
                        Circle().fill(line.color).frame(width: 6, height: 6)
                        Text("\(line.name) \(format(point.value))")
                    }
                }
            }
            .font(.caption2)
            .monospacedDigit()
            .fixedSize()
            .padding(6)
            .background(.regularMaterial, in: .rect(cornerRadius: 6))
            .alignmentGuide(.leading) { size in
                x > width / 2 ? size.width + 8 - x : -(x + 8)
            }
            .allowsHitTesting(false)
        }
    }
}

struct LegendLabel: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(name)
        }
    }
}
