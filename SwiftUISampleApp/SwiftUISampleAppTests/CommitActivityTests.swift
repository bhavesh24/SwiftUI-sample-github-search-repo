//
//  CommitActivityTests.swift
//  SwiftUISampleAppTests
//

import Foundation
import SwiftUI
import Testing
@testable import SwiftUISampleApp

/// The commit activity model, the heatmap's layout helpers, and the detail screen's
/// display helpers on `Repo`. Main actor, because the heatmap's helpers belong to a view.
@MainActor
struct CommitActivityTests {

    // MARK: - Decoding

    @Test func decodesWeeks() throws {
        let json = #"[{"week":1766275200,"total":6,"days":[0,1,2,3,0,0,0]}]"#
        let weeks = try JSONDecoder().decode([CommitWeek].self, from: Data(json.utf8))

        let week = try #require(weeks.first)
        #expect(week.week == 1_766_275_200)
        #expect(week.id == 1_766_275_200)
        #expect(week.total == 6)
        #expect(week.days == [0, 1, 2, 3, 0, 0, 0])
        #expect(week.weekStart == Date(timeIntervalSince1970: 1_766_275_200))
    }

    @Test func missingFieldsDecodeAsNil() throws {
        let week = try JSONDecoder().decode(CommitWeek.self, from: Data("{}".utf8))

        #expect(week.week == nil)
        #expect(week.total == nil)
        #expect(week.days == nil)
        #expect(week.weekStart == nil)
        #expect(week.commitCount == 0)
    }

    @Test func roundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(CommitWeek.sampleYear)
        #expect(try JSONDecoder().decode([CommitWeek].self, from: data) == CommitWeek.sampleYear)
    }

    @Test func commitCountFallsBackToSumOfDays() {
        #expect(CommitWeek(total: 9, days: [1, 1]).commitCount == 9)
        #expect(CommitWeek(days: [1, 2, 3]).commitCount == 6)
    }

    // MARK: - Heatmap cells

    @Test func levelsBucketCommitCounts() {
        let expected = [(-1, 0), (0, 0), (1, 1), (2, 1), (3, 2), (5, 2), (6, 3), (10, 3), (11, 4), (500, 4)]
        for (count, level) in expected {
            #expect(CommitActivity.level(for: count) == level, "count \(count)")
        }
        #expect((0..<CommitActivity.levelCount).map(CommitActivity.levelDescription).count == 5)
        #expect(CommitActivity.levelDescription(0) == "No commits")
        #expect(CommitActivity.levelDescription(4) == "11 or more commits")
    }

    @Test func daysAreLaidOutPerWeekInUTC() {
        let start = 1_766_275_200
        let weeks = [
            CommitWeek(week: start - 7 * 86_400, total: 3, days: [0, 1, 2, 0, 0, 0, 0]),
            CommitWeek(week: nil, total: 99, days: [9, 9, 9, 9, 9, 9, 9]),
            CommitWeek(week: start, total: 12, days: [12, 0, 0, 0, 0, 0, 0, 5]),
        ]

        let days = CommitActivity.days(in: weeks)

        #expect(days.count == 14, "undated weeks are skipped and extra days are ignored")
        #expect(days[2].weekIndex == 0)
        #expect(days[2].weekday == 2)
        #expect(days[2].count == 2)
        #expect(days[2].level == 1)
        #expect(days[2].date == Date(timeIntervalSince1970: TimeInterval(start - 5 * 86_400)))
        #expect(days[7].weekIndex == 1)
        #expect(days[7].weekday == 0)
        #expect(days[7].level == 4)
        #expect(Set(days.map(\.id)).count == days.count)
        #expect(CommitActivity.total(of: weeks) == 114)
    }

    @Test func sampleYearHasFiftyTwoConsecutiveWeeks() {
        let weeks = CommitWeek.sampleYear
        #expect(weeks.count == 52)
        #expect(weeks.last?.week == CommitWeek.sampleLastWeekStart)
        #expect(zip(weeks, weeks.dropFirst()).allSatisfy { ($1.week ?? 0) - ($0.week ?? 0) == 7 * 86_400 })
        #expect(weeks.allSatisfy { $0.commitCount == ($0.days ?? []).reduce(0, +) })
    }

    @Test func dayFormatUsesUTC() {
        #expect(CommitActivity.dayFormat.timeZone == TimeZone(identifier: "UTC"))
    }

    // MARK: - Heatmap layout

    @Test func visibleWeeksFollowTheWidth() {
        #expect(CommitHeatmapView.visibleWeeks(forWidth: 0, weekCount: 52) == 8)
        #expect(CommitHeatmapView.visibleWeeks(forWidth: 36 + 14 * 20, weekCount: 52) == 20)
        #expect(CommitHeatmapView.visibleWeeks(forWidth: 2000, weekCount: 52) == 52)
        #expect(CommitHeatmapView.visibleWeeks(forWidth: 2000, weekCount: 0) == 1)
    }

    @Test func monthLabelsMarkTheFirstWeekOfEachMonth() {
        let weeks = CommitWeek.sampleYear
        let positions = CommitHeatmapView.monthStartPositions(in: weeks)

        #expect((11...12).contains(positions.count))
        #expect(!positions.contains(0), "no label at the leading edge")
        let labels = positions.compactMap { CommitHeatmapView.monthLabel(at: $0, in: weeks) }
        #expect(labels.count == positions.count)
        #expect(labels.last == Date(timeIntervalSince1970: TimeInterval(CommitWeek.sampleLastWeekStart))
            .formatted(.dateTime.month(.abbreviated)))
        #expect(CommitHeatmapView.monthLabel(at: 99, in: weeks) == nil)
        #expect(CommitHeatmapView.monthStartPositions(in: [CommitWeek()]).isEmpty)
    }

    @Test func positionsMapToWeeksAndWeekdays() {
        let weeks = CommitWeek.sampleYear
        #expect(CommitHeatmapView.week(at: 0.4, in: weeks) == weeks[0])
        #expect(CommitHeatmapView.week(at: 51.9, in: weeks) == weeks[51])
        #expect(CommitHeatmapView.week(at: 52, in: weeks) == nil)
        #expect(CommitHeatmapView.week(at: -1, in: weeks) == nil)

        for weekday in 0..<7 {
            #expect(CommitHeatmapView.weekday(forRow: CommitHeatmapView.row(forWeekday: weekday) + 0.5) == weekday)
        }
        #expect(CommitHeatmapView.row(forWeekday: 0) == 6, "Sunday is the top row")
        #expect(CommitHeatmapView.weekday(forRow: 99) == 0)
        #expect(CommitHeatmapView.weekday(forRow: -5) == 6)
        #expect(CommitHeatmapView.weekdaySymbols.count == 7)
        #expect(CommitHeatmapView.levelColors.count == CommitActivity.levelCount)
    }

    // MARK: - Weeks table

    @Test func weeksTableShowsEveryColumnFromTheMinimumWidth() {
        let minimum = CommitWeeksTable.minimumTableWidth

        #expect(CommitWeeksTable.showsAllColumns(forWidth: minimum))
        #expect(CommitWeeksTable.showsAllColumns(forWidth: 1366))
        #expect(!CommitWeeksTable.showsAllColumns(forWidth: minimum - 1))
        #expect(!CommitWeeksTable.showsAllColumns(forWidth: 0), "Before the first measurement")
    }

    @Test func weeksTableReadsEachDayAndTreatsMissingDaysAsZero() {
        let week = CommitWeek(week: 1_766_275_200, total: 21, days: [0, 1, 2, 3, 4, 5, 6])

        for weekday in 0..<7 {
            #expect(CommitWeeksTable.commitCount(in: week, weekday: weekday) == weekday)
        }
        #expect(CommitWeeksTable.commitCount(in: week, weekday: 7) == 0)
        #expect(CommitWeeksTable.commitCount(in: CommitWeek(days: [9, 9]), weekday: 5) == 0, "Short days array")
        #expect(CommitWeeksTable.commitCount(in: CommitWeek(), weekday: 0) == 0, "No days array")
    }

    // MARK: - Repo display helpers

    @Test func sampleRepoDecodesEveryDisplayedField() throws {
        let repo = Repo.sample

        #expect(repo.full_name == "apple/swift")
        #expect(repo.displayName == "swift")
        #expect(repo.htmlURL == URL(string: "https://github.com/apple/swift"))
        #expect(repo.homepageURL == URL(string: "https://swift.org"))
        #expect(repo.ownerURL == URL(string: "https://github.com/apple"))
        #expect(repo.license?.name == "Apache License 2.0")
        #expect(repo.badges == ["Public"])
        #expect(repo.sizeMeasurement == Measurement(value: 1_048_576, unit: .kilobytes))
        let created = try #require(repo.createdDate)
        #expect(created == Date(timeIntervalSince1970: 1_445_634_907))
        #expect(repo.updatedDate != nil)
        #expect(repo.pushedDate != nil)
        #expect(Repo.sampleList.count == 10)
    }

    @Test func missingOrEmptyValuesGiveNoDisplayValue() {
        let repo = Repo(full_name: "a/b", created_at: "not a date", homepage: "")

        #expect(repo.displayName == "a/b")
        #expect(Repo().displayName == "Repository")
        #expect(repo.homepageURL == nil)
        #expect(repo.htmlURL == nil)
        #expect(repo.ownerURL == nil)
        #expect(repo.createdDate == nil)
        #expect(repo.pushedDate == nil)
        #expect(repo.sizeMeasurement == nil)
        #expect(repo.badges.isEmpty)
    }

    @Test func badgesListFlagsThatAreSet() {
        let repo = Repo(isPrivate: true, fork: true, archived: true, is_template: true)
        #expect(repo.badges == ["Private", "Archived", "Fork", "Template"])
        #expect(Repo(isPrivate: false, visibility: "").badges == ["Public"])
        #expect(Repo(isPrivate: true, visibility: "internal").badges == ["Internal"])
    }
}
