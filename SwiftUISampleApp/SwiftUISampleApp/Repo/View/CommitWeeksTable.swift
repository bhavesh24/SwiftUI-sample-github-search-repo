//
//  CommitWeeksTable.swift
//  SwiftUISampleApp
//
//  The heatmap's data as text, newest week first: a grid with a column per weekday where
//  it fits, and List rows where it doesn't.
//

import SwiftUI

/// Weeks that have a start date, newest first.
private func newestFirst(_ weeks: [CommitWeek]) -> [CommitWeek] {
    weeks.filter { $0.weekStart != nil }.reversed()
}

/// A grid with a column per weekday, for the regular-width activity pane.
///
/// This measures the width it actually gets, because each pane of a split layout can be
/// narrow even on a large screen: when all columns fit it shows the grid, otherwise one
/// row per week.
///
/// It uses `Grid` rather than `Table`. A `Table` decides for itself when to hide every
/// column after the first, and inside `ArrangementView` on iPhone Duo it does so even
/// with plenty of room and a regular size class. A `Grid` always shows every column.
struct CommitWeeksTable: View {
    let weeks: [CommitWeek]
    @State private var width: CGFloat = 0

    /// Room for the week, total and seven day columns.
    static let minimumTableWidth: CGFloat = 440

    /// Whether `width` has room for every column.
    static func showsAllColumns(forWidth width: CGFloat) -> Bool {
        width >= minimumTableWidth
    }

    /// Commits on `weekday` (0 is Sunday), or 0 when the API left the day out.
    static func commitCount(in week: CommitWeek, weekday: Int) -> Int {
        guard let days = week.days, days.indices.contains(weekday) else { return 0 }
        return days[weekday]
    }

    /// Full weekday names, Sunday first, for VoiceOver.
    private static let fullWeekdaySymbols = Calendar(identifier: .gregorian).weekdaySymbols

    var body: some View {
        // Measure the space on offer, not the content: the grid and the list can size
        // themselves slightly differently, and measuring them could flip between the two.
        Color.clear
            .overlay {
                if Self.showsAllColumns(forWidth: width) {
                    grid
                } else {
                    List {
                        CommitWeekRows(weeks: weeks)
                    }
                    .listStyle(.plain)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail.weeksTable")
    }

    private var grid: some View {
        ScrollView {
            Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 10) {
                GridRow {
                    headerCell("Week of")
                    headerCell("Total")
                        .gridColumnAlignment(.trailing)
                    ForEach(CommitHeatmapView.weekdaySymbols.indices, id: \.self) { weekday in
                        headerCell(CommitHeatmapView.weekdaySymbols[weekday])
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .gridColumnAlignment(.trailing)
                    }
                }
                ForEach(newestFirst(weeks)) { week in
                    Divider()
                    GridRow {
                        weekStartText(week)
                            // Keep the whole date; the day columns share what's left.
                            .fixedSize(horizontal: true, vertical: false)
                        Text(week.commitCount, format: .number)
                            .monospacedDigit()
                            .bold()
                            .accessibilityLabel("Total: \(week.commitCount) commits")
                        ForEach(0..<7, id: \.self) { weekday in
                            dayCell(week, weekday)
                        }
                    }
                    .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private func headerCell(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private func dayCell(_ week: CommitWeek, _ weekday: Int) -> some View {
        let count = Self.commitCount(in: week, weekday: weekday)
        return Text(count, format: .number)
            .monospacedDigit()
            .foregroundStyle(count == 0 ? .secondary : .primary)
            .accessibilityLabel("\(Self.fullWeekdaySymbols[weekday]): \(count) commits")
    }
}

/// One List row per week. Use inside a List at compact width.
struct CommitWeekRows: View {
    let weeks: [CommitWeek]

    var body: some View {
        ForEach(newestFirst(weeks)) { week in
            LabeledContent {
                Text("\(week.commitCount) commits")
                    .monospacedDigit()
            } label: {
                weekStartText(week)
            }
        }
    }
}

@ViewBuilder
private func weekStartText(_ week: CommitWeek) -> some View {
    if let start = week.weekStart {
        Text(start, format: CommitActivity.dayFormat)
    }
}

#if DEBUG
#Preview("Table") {
    CommitWeeksTable(weeks: CommitWeek.sampleYear)
}

#Preview("Rows") {
    List {
        CommitWeekRows(weeks: CommitWeek.sampleYear)
    }
}
#endif
