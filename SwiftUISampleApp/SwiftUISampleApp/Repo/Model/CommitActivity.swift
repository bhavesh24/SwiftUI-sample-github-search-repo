//
//  CommitActivity.swift
//  SwiftUISampleApp
//
//  One year of weekly commit counts from GitHub's
//  [commit activity](https://docs.github.com/en/rest/metrics/statistics#get-the-last-year-of-commit-activity)
//  API, plus helpers that turn it into heatmap cells.
//

import Foundation

/// One week of commits. Like the other models, property names match the JSON keys
/// and every field is optional.
struct CommitWeek: Codable, Hashable, Identifiable, Sendable {
    /// Start of the week (Sunday, 00:00 UTC) as a Unix timestamp.
    let week: Int?
    /// Commits in the whole week.
    let total: Int?
    /// Commits per day, Sunday first.
    let days: [Int]?

    var id: Int? { week }

    enum CodingKeys: String, CodingKey {
        case week = "week"
        case total = "total"
        case days = "days"
    }

    init(week: Int? = nil, total: Int? = nil, days: [Int]? = nil) {
        self.week = week
        self.total = total
        self.days = days
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        week = try values.decodeIfPresent(Int.self, forKey: .week)
        total = try values.decodeIfPresent(Int.self, forKey: .total)
        days = try values.decodeIfPresent([Int].self, forKey: .days)
    }

    var weekStart: Date? {
        week.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    /// The week's total, falling back to the sum of `days` when `total` is missing.
    var commitCount: Int {
        total ?? days?.reduce(0, +) ?? 0
    }
}

/// One cell of the heatmap: a single day's commits.
struct CommitDay: Identifiable, Hashable, Sendable {
    /// Position of the day's week in the year, oldest first.
    let weekIndex: Int
    /// 0 is Sunday, 6 is Saturday, matching the API's `days` array.
    let weekday: Int
    let date: Date
    let count: Int

    var id: Int { weekIndex * 7 + weekday }
    var level: Int { CommitActivity.level(for: count) }
}

/// The result of asking GitHub for commit activity. GitHub answers HTTP 202 while it's
/// still computing the statistics, which is `computing` here.
enum CommitActivityResult: Equatable, Sendable {
    case ready([CommitWeek])
    case computing
}

enum CommitActivity {
    /// Number of color levels, including 0 for "no commits".
    static let levelCount = 5

    /// Buckets a day's commit count into a color level: 0, 1–2, 3–5, 6–10, 11+.
    static func level(for count: Int) -> Int {
        switch count {
        case ..<1: 0
        case 1...2: 1
        case 3...5: 2
        case 6...10: 3
        default: 4
        }
    }

    /// The commit range each level covers, for the legend and accessibility.
    static func levelDescription(_ level: Int) -> String {
        switch level {
        case ..<1: "No commits"
        case 1: "1–2 commits"
        case 2: "3–5 commits"
        case 3: "6–10 commits"
        default: "11 or more commits"
        }
    }

    /// Flattens weeks into one cell per day. Weeks without a start date are skipped, and
    /// days are counted from the week's start in UTC, the time zone GitHub uses.
    static func days(in weeks: [CommitWeek]) -> [CommitDay] {
        weeks.filter { $0.weekStart != nil }.enumerated().flatMap { index, week -> [CommitDay] in
            guard let start = week.weekStart else { return [] }
            return (week.days ?? []).prefix(7).enumerated().map { weekday, count in
                CommitDay(
                    weekIndex: index,
                    weekday: weekday,
                    date: start.addingTimeInterval(TimeInterval(weekday) * 24 * 60 * 60),
                    count: count
                )
            }
        }
    }

    /// Formats a day of a commit week. Uses UTC, the time zone of GitHub's weeks.
    static let dayFormat: Date.FormatStyle = {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().year()
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return style
    }()

    /// Total commits across all weeks.
    static func total(of weeks: [CommitWeek]) -> Int {
        weeks.reduce(0) { $0 + $1.commitCount }
    }
}
