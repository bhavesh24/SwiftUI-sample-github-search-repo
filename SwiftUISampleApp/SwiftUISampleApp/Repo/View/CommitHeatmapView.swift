//
//  CommitHeatmapView.swift
//  SwiftUISampleApp
//
//  A year of commits as a weeks × weekdays heatmap, drawn with Swift Charts.
//

import Charts
import SwiftUI

struct CommitHeatmapView: View {
    let weeks: [CommitWeek]

    /// How many weeks fit on screen; the rest scroll. Updated from the view's width.
    @State private var visibleWeeks = 26
    @State private var selectedPosition: Double?

    /// Weekday names, Sunday first, matching the API's `days` array.
    static let weekdaySymbols = Calendar(identifier: .gregorian).shortWeekdaySymbols

    /// Colors for levels 0–4: neutral gray for no commits, then one hue from light to dark.
    static let levelColors: [Color] = [
        Color(.heatmapLevel0), Color(.heatmapLevel1), Color(.heatmapLevel2),
        Color(.heatmapLevel3), Color(.heatmapLevel4),
    ]

    /// Width of one week's column, including the gap, used to decide how many weeks fit.
    static let preferredColumnWidth: CGFloat = 14
    /// Room for the weekday labels on the leading edge.
    static let axisLabelWidth: CGFloat = 36

    private var datedWeeks: [CommitWeek] { weeks.filter { $0.weekStart != nil } }

    var body: some View {
        let datedWeeks = datedWeeks
        let days = CommitActivity.days(in: datedWeeks)
        let weekCount = datedWeeks.count

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Commits in the last year")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(CommitActivity.total(of: datedWeeks), format: .number)
                    .font(.headline.monospacedDigit())
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("detail.commitTotal")

            chart(days: days, weeks: datedWeeks)
                .frame(height: 150)
                .chartScrollableAxes(visibleWeeks < weekCount ? .horizontal : [])
                .chartXVisibleDomain(length: Double(min(visibleWeeks, max(weekCount, 1))))
                // Start scrolled to the most recent weeks.
                .chartScrollPosition(initialX: Double(max(weekCount - visibleWeeks, 0)))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    visibleWeeks = Self.visibleWeeks(forWidth: width, weekCount: weekCount)
                }
                .accessibilityIdentifier("detail.heatmap")

            footer(weeks: datedWeeks)
        }
    }

    // MARK: - Chart

    private func chart(days: [CommitDay], weeks: [CommitWeek]) -> some View {
        Chart(days) { day in
            Self.cell(for: day)
        }
        .chartXScale(domain: 0...Double(max(weeks.count, 1)))
        .chartYScale(domain: 0...7)
        .chartXAxis {
            AxisMarks(values: Self.monthStartPositions(in: weeks)) { value in
                AxisValueLabel(anchor: .topLeading) {
                    if let position = value.as(Double.self), let label = Self.monthLabel(at: position, in: weeks) {
                        Text(label)
                    }
                }
            }
        }
        .chartYAxis {
            // Label every other day, like GitHub, to keep the axis readable.
            AxisMarks(position: .leading, values: [1, 3, 5].map { Self.row(forWeekday: $0) + 0.5 }) { value in
                AxisValueLabel {
                    if let position = value.as(Double.self) {
                        Text(Self.weekdaySymbols[Self.weekday(forRow: position)])
                    }
                }
            }
        }
        .chartXSelection(value: $selectedPosition)
    }

    /// One day's cell. Both axes use numeric positions: weeks (not dates) keep every column
    /// aligned to GitHub's UTC weeks whatever the device's time zone, and each cell fills
    /// its slot apart from a small gap.
    private static func cell(for day: CommitDay) -> some ChartContent {
        let row = row(forWeekday: day.weekday)
        let column = Double(day.weekIndex)
        let label = Text(day.date, format: CommitActivity.dayFormat)
        let value = Text("\(day.count) commits")
        return RectangleMark(
            xStart: .value("Week", column + cellInset),
            xEnd: .value("Week", column + 1 - cellInset),
            yStart: .value("Day", row + cellInset),
            yEnd: .value("Day", row + 1 - cellInset)
        )
        .foregroundStyle(levelColors[day.level])
        .cornerRadius(2)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    @ViewBuilder
    private func footer(weeks: [CommitWeek]) -> some View {
        if let position = selectedPosition, let week = Self.week(at: position, in: weeks), let start = week.weekStart {
            Text("Week of \(start.formatted(CommitActivity.dayFormat)): \(week.commitCount) commits")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            legend
        }
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Spacer()
            Text("Less")
            ForEach(0..<CommitActivity.levelCount, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Self.levelColors[level])
                    .frame(width: 10, height: 10)
            }
            Text("More")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Darker cells mean more commits")
    }

    // MARK: - Helpers

    /// Gap on each side of a cell, as a fraction of its slot.
    static let cellInset = 0.08

    /// The chart's y position of a weekday's row. Sunday is the top row, so it gets the
    /// highest value.
    static func row(forWeekday weekday: Int) -> Double {
        Double(6 - weekday)
    }

    /// The weekday whose row contains the y position `row`.
    static func weekday(forRow row: Double) -> Int {
        min(max(6 - Int(row.rounded(.down)), 0), 6)
    }

    /// How many weeks fit in `width` at about `preferredColumnWidth` each: at least 8,
    /// at most all of them.
    static func visibleWeeks(forWidth width: CGFloat, weekCount: Int) -> Int {
        let fitting = Int((width - axisLabelWidth) / preferredColumnWidth)
        return min(max(fitting, 8), max(weekCount, 1))
    }

    /// Positions of the first week of each month, for the axis labels.
    static func monthStartPositions(in weeks: [CommitWeek]) -> [Double] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        var positions: [Double] = []
        var previousMonth: Int?
        for (index, week) in weeks.enumerated() {
            guard let start = week.weekStart else { continue }
            let month = calendar.component(.month, from: start)
            if month != previousMonth, index > 0 {
                positions.append(Double(index))
            }
            previousMonth = month
        }
        return positions
    }

    static func monthLabel(at position: Double, in weeks: [CommitWeek]) -> String? {
        guard let start = week(at: position, in: weeks)?.weekStart else { return nil }
        var style = Date.FormatStyle.dateTime.month(.abbreviated)
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return start.formatted(style)
    }

    /// The week whose column contains `position`.
    static func week(at position: Double, in weeks: [CommitWeek]) -> CommitWeek? {
        let index = Int(position.rounded(.down))
        return weeks.indices.contains(index) ? weeks[index] : nil
    }
}

#if DEBUG
#Preview {
    CommitHeatmapView(weeks: CommitWeek.sampleYear)
        .padding()
}
#endif
