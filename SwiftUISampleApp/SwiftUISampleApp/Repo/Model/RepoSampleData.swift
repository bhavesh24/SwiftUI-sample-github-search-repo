//
//  RepoSampleData.swift
//  SwiftUISampleApp
//
//  Fixed sample data for Xcode previews and unit tests. Debug builds only.
//  Owners have no avatar URL, so nothing here reaches the network.
//

#if DEBUG
import Foundation

extension Repo {
    /// A repo with every field the detail screen shows.
    static let sample = decodeSample(#"""
    {
      "id": 44838949,
      "name": "swift",
      "full_name": "apple/swift",
      "private": false,
      "owner": { "login": "apple", "id": 10639145, "type": "Organization", "html_url": "https://github.com/apple" },
      "html_url": "https://github.com/apple/swift",
      "description": "The Swift Programming Language",
      "fork": false,
      "created_at": "2015-10-23T21:15:07Z",
      "updated_at": "2025-12-18T09:12:44Z",
      "pushed_at": "2025-12-18T08:55:02Z",
      "git_url": "git://github.com/apple/swift.git",
      "ssh_url": "git@github.com:apple/swift.git",
      "clone_url": "https://github.com/apple/swift.git",
      "homepage": "https://swift.org",
      "size": 1048576,
      "stargazers_count": 67000,
      "watchers_count": 67000,
      "language": "C++",
      "has_issues": true,
      "forks_count": 10300,
      "archived": false,
      "open_issues_count": 7800,
      "license": { "key": "apache-2.0", "name": "Apache License 2.0", "spdx_id": "Apache-2.0" },
      "is_template": false,
      "topics": ["swift", "compiler", "programming-language", "llvm"],
      "visibility": "public",
      "default_branch": "main"
    }
    """#)

    /// A repo with only a name, like the smallest search result.
    static let minimalSample = Repo(id: 1, name: "tiny", full_name: "someone/tiny")

    /// Ten repos for the results list.
    static let sampleList: [Repo] = [sample] + (2...10).map { (number: Int) -> Repo in
        Repo(id: number, name: "sample-\(number)", full_name: "sample/sample-\(number)")
    }

    private static func decodeSample(_ json: String) -> Repo {
        (try? JSONDecoder().decode(Repo.self, from: Data(json.utf8))) ?? Repo(id: 0, full_name: "sample/repo")
    }
}

extension CommitWeek {
    /// Start of the last sample week: Sunday 21 December 2025, 00:00 UTC.
    static let sampleLastWeekStart = 1_766_275_200

    /// 52 weeks with a repeatable mix of quiet and busy days.
    static let sampleYear: [CommitWeek] = (0..<52).map { index in
        let days = (0..<7).map { weekday -> Int in
            let isWeekend = weekday == 0 || weekday == 6
            let value = (index * 7 + weekday) * 37 % 17
            return isWeekend ? value / 6 : value
        }
        return CommitWeek(
            week: sampleLastWeekStart - (51 - index) * 7 * 24 * 60 * 60,
            total: days.reduce(0, +),
            days: days
        )
    }
}
#endif
