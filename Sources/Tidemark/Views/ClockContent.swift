import SwiftUI

struct ClockContent: View {
    let worldClocks: [String]

    @ViewState private var monthOffset = 0

    private let calendar = Calendar.current

    private var month: Date {
        let start = calendar.dateInterval(of: .month, for: .now)?.start ?? .now
        return calendar.date(byAdding: .month, value: monthOffset, to: start) ?? start
    }

    /// The days of the month, preceded by blanks to align the first with its weekday.
    private var cells: [Date?] {
        let blanks = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: month) ?? 1..<2
        let dates = days.map { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        let filled = Array(repeating: nil, count: blanks) + dates
        // Always six weeks, so that the dropdown keeps its size between months.
        return filled + Array(repeating: nil, count: 42 - filled.count)
    }

    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            VStack(alignment: .leading, spacing: 14) {
                Text(timeline.date, format: .dateTime.hour().minute().second())
                    .font(.largeTitle.weight(.semibold)).monospacedDigit()
                calendarGrid(today: timeline.date)
                if !worldClocks.isEmpty {
                    PanelSection(title: "World clocks") {
                        ForEach(worldClocks, id: \.self) { worldClock($0, at: timeline.date) }
                    }
                }
            }
        }
    }

    private func calendarGrid(today: Date) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(month, format: .dateTime.month(.wide).year()).font(.callout.weight(.semibold))
                Spacer()
                Button("Previous month", systemImage: "chevron.left") { monthOffset -= 1 }
                Button("Today", systemImage: "circle.fill") { monthOffset = 0 }.imageScale(.small)
                Button("Next month", systemImage: "chevron.right") { monthOffset += 1 }
            }
            .buttonStyle(.borderless)
            .labelStyle(.iconOnly)
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 0), count: 7), spacing: 2) {
                ForEach(weekdays.indices, id: \.self) {
                    Text(weekdays[$0]).font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(cells.indices, id: \.self) { index in
                    if let date = cells[index] {
                        let isToday = calendar.isDate(date, inSameDayAs: today)
                        Text(calendar.component(.day, from: date), format: .number)
                            .font(.callout.weight(isToday ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(isToday ? .white : .primary)
                            .frame(width: 26, height: 24)
                            .background(isToday ? Theme.first : .clear, in: .circle)
                    } else {
                        Color.clear.frame(height: 24)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func worldClock(_ identifier: String, at date: Date) -> some View {
        if let zone = TimeZone(identifier: identifier) {
            let time = Date.FormatStyle(timeZone: zone).weekday(.abbreviated).hour().minute()
            ValueRow(label: zone.city, value: date.formatted(time))
        }
    }
}

extension TimeZone {
    var city: String {
        (identifier.components(separatedBy: "/").last ?? identifier).replacing("_", with: " ")
    }
}
