# Data models

This folder holds the `Codable` structs that decode GitHub's
[Search repositories](https://docs.github.com/en/rest/search/search#search-repositories)
and [commit activity](https://docs.github.com/en/rest/metrics/statistics#get-the-last-year-of-commit-activity)
responses. They are plain values. Apart from decoding and identity, the only logic
is small display helpers (`Repo+Display.swift`, `CommitActivity`).

```
RepoContainer                (search response body)
 └── items: [Repo]
       ├── owner: Owner
       └── license: License

[CommitWeek]                 (commit activity response body, 52 weeks)
```

| Type | File | Role | Used by the UI |
|---|---|---|---|
| `RepoContainer` | [`Repo.swift`](Repo.swift) | Top-level response body | `items` |
| `Repo` | [`Repo.swift`](Repo.swift) | One repository | `id`, `name`, `full_name`, `owner`, `description`, the flags behind the badges, stats, `language`, `license`, `topics`, `default_branch`, dates, links |
| `Owner` | [`Owner.swift`](Owner.swift) | User or organization that owns a repo | `avatar_url`, `login`, `type`, `html_url` |
| `License` | [`License.swift`](License.swift) | Repo license | `name` (detail screen) |
| `CommitWeek` | [`CommitActivity.swift`](CommitActivity.swift) | One week of commits | `week`, `total`, `days` (heatmap and weekly table) |

## Design rules

- **Property names match the JSON keys.** They use snake_case (`full_name`,
  `avatar_url`, `stargazers_count`) so the `CodingKeys` map one-to-one and the
  structs are easy to check against the API docs. The one exception is
  `Repo.isPrivate`, which maps to the JSON key `private` because that's a Swift
  keyword.
- **Every property is optional.** Each `init(from:)` uses `decodeIfPresent`, so a
  missing or `null` field becomes `nil` and doesn't fail the whole response. The
  API leaves out or nulls many fields (`license`, `description`, `homepage`,
  `mirror_url`, ...), so this keeps the decoding tolerant.
- **Dates stay strings.** `created_at`, `updated_at` and `pushed_at` are raw
  ISO 8601 `String`s. Parse them where they're displayed if that's ever needed.
- **No decoder configuration is needed.** `RepoViewModel` decodes with a plain
  `JSONDecoder()`. There's no key-decoding strategy, because the names already match.

## `RepoContainer`

| Field | Type | Meaning |
|---|---|---|
| `total_count` | `Int?` | Total number of matches on GitHub, not just this page |
| `incomplete_results` | `Bool?` | `true` if GitHub timed out before finding every match |
| `items` | `[Repo]?` | The current page of results |

`RepoViewModel.getRepos(keyword:)` decodes this type and publishes
`items ?? []`. The other two fields aren't used yet.

## `Repo`

A single repository with about 80 fields, matching the API's repository object.

| Group | Fields |
|---|---|
| Identity | `id`, `node_id`, `name`, `full_name`, `owner`, `description` |
| Flags | `isPrivate`, `fork`, `archived`, `disabled`, `is_template`, `allow_forking`, `web_commit_signoff_required`, `has_issues`, `has_projects`, `has_downloads`, `has_wiki`, `has_pages`, `has_discussions`, `visibility` |
| Stats | `stargazers_count`, `watchers_count`, `watchers`, `forks_count`, `forks`, `open_issues_count`, `open_issues`, `size`, `score` |
| Metadata | `language`, `topics`, `license`, `default_branch`, `homepage`, `created_at`, `updated_at`, `pushed_at` |
| URLs | `html_url`, `url`, `git_url`, `ssh_url`, `clone_url`, `svn_url`, `mirror_url`, plus about 35 API endpoint templates (`forks_url`, `issues_url`, `pulls_url`, ...) |

### Identity and equality

`Repo` conforms to `Identifiable` and `Hashable`, so `ForEach` in `RepoView` can
use it directly.

- `hash(into:)` and `==` look **only at `id`**. Two values with the same `id`
  are equal even if their other fields differ.
- `id` is `Int?`. GitHub always sends one, but if several items arrived without
  an `id` they would all have the same identity (`nil`) in SwiftUI lists.

### Memberwise initializer

`Repo` declares an `init` where every parameter defaults to `nil`, so previews
and tests can build a value in one line:

```swift
Repo(id: 1, full_name: "apple/swift", owner: owner)
```

When you add a property, add it to `CodingKeys`, `init(from:)` **and** this
initializer.

### Display helpers (`Repo+Display.swift`)

The detail screen reads these instead of the raw strings:

| Helper | From | Notes |
|---|---|---|
| `displayName` | `name`, `full_name` | The navigation title |
| `htmlURL`, `homepageURL`, `ownerURL` | `html_url`, `homepage`, `owner.html_url` | `nil` for missing or empty strings. GitHub often sends `homepage: ""` |
| `createdDate`, `updatedDate`, `pushedDate` | `created_at`, `updated_at`, `pushed_at` | Parsed as ISO 8601 |
| `badges` | `visibility` (or `isPrivate`), `archived`, `fork`, `is_template` | e.g. `["Public", "Archived"]` |
| `sizeMeasurement` | `size` | The API reports kilobytes |

The detail screen leaves out `watchers_count` and `watchers`, which repeat
`stargazers_count` in the search API. `open_issues_count` includes open pull
requests, so it's labelled "Open issues & PRs".

## `Owner`

The user or organization that owns a repo: `login`, `id`, `node_id`,
`avatar_url`, `gravatar_id`, `type` (`"User"` or `"Organization"`), `site_admin`,
and profile/API URLs (`html_url`, `repos_url`, `followers_url`, ...).

The app reads only `avatar_url`. `AvatarViewModel` adds an `s=96` size parameter
to it before downloading the image.

## `License`

`key`, `name`, `spdx_id`, `url`, `node_id`. It's decoded as part of `Repo`, but
nothing displays it yet.

## `CommitWeek` and `CommitActivity`

`GET /repos/{owner}/{repo}/stats/commit_activity` returns the last 52 weeks:

| Field | Type | Meaning |
|---|---|---|
| `week` | `Int?` | Start of the week: Sunday, 00:00 UTC, as a Unix timestamp. Also the `id` |
| `total` | `Int?` | Commits that week. `commitCount` falls back to the sum of `days` |
| `days` | `[Int]?` | Commits per day, Sunday first |

GitHub answers **202 Accepted** while it's still computing the statistics, and
**204 No Content** for a repo with no commits. `NetworkManager.getCommitActivity`
returns a `CommitActivityResult`: `.computing` for 202, and `.ready(weeks)` otherwise.

`CommitActivity` holds the heatmap helpers:
- `days(in:)` flattens weeks into one `CommitDay` per cell. Days are counted from
  the week's start in UTC.
- `level(for:)` buckets a day's count into a color level: 0, 1–2, 3–5, 6–10, 11+.
- `total(of:)`, and `dayFormat`, a UTC date format.

## Sample data (Debug only)

`RepoSampleData.swift` provides `Repo.sample` (every displayed field),
`Repo.minimalSample`, `Repo.sampleList` and `CommitWeek.sampleYear` (52 fixed weeks).
Previews, unit tests and the UI-test stub use them. The owners have no avatar URL,
so nothing reaches the network.

## Where these types are used

| Consumer | What it does with the models |
|---|---|
| `Repo/ViewModel/RepoViewModel.swift` | Decodes `RepoContainer` from `NetworkManager.getData(queryParams:)` and publishes `[Repo]` |
| `Repo/View/RepoView.swift` | `ForEach(repoViewModel.repos)`, which relies on `Identifiable`. `List(selection:)` and `NavigationLink(value:)`, which rely on `Hashable` |
| `Repo/View/RepoRow.swift` | Shows `full_name` and passes `owner?.avatar_url` to `AvatarView` |
| `Repo/ViewModel/RepoDetailViewModel.swift` | Loads `[CommitWeek]` for a repo's `full_name` |
| `Repo/View/RepoInfoSections.swift` | Shows the repo's fields through the display helpers |
| `Repo/View/CommitHeatmapView.swift`, `CommitWeeksTable.swift` | Draw `CommitDay`s and list `CommitWeek`s |
| `Network/UITestStubURLProtocol.swift` | Builds stub JSON in these shapes for UI tests |
| `SwiftUISampleAppTests/ModelTests.swift` | Covers decoding, the `private` key mapping, and id-based equality |
| `SwiftUISampleAppTests/CommitActivityTests.swift` | Covers `CommitWeek` decoding, the heatmap helpers and the display helpers |

## Changing the models

1. Name the property after its JSON key and make it optional.
2. Add it to `CodingKeys`, `init(from:)` (with `decodeIfPresent`) and, for
   `Repo`, the memberwise initializer.
3. Add a decoding case to `ModelTests.swift`.
4. A new model **file** must be registered in `project.pbxproj` by hand (see
   *Adding files* in `CLAUDE.md`).

See also: [View hierarchy](../View/ViewHierarchy.md).
