# SwiftUI-sample-github-search-repo

[![CI](https://github.com/bhavesh24/SwiftUI-sample-github-search-repo/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/bhavesh24/SwiftUI-sample-github-search-repo/actions/workflows/ci.yml)

A SwiftUI iOS app that searches GitHub repositories and shows each one's details, including a commit-activity heatmap.

## Features
- **Search:** finds repositories by keyword with GitHub's [Search repositories API](https://docs.github.com/en/rest/search/search#search-repositories). Results show each owner's avatar, cached on disk.
- **Detail screen:** the repo's description, stats, license and links, plus a heatmap and weekly table of its commits over the last year. The commit data comes from the [commit activity API](https://docs.github.com/en/rest/metrics/statistics#get-the-last-year-of-commit-activity). While GitHub is still computing the stats, the app retries automatically.
- **Adaptive layout:** a split view on iPad, with results beside the detail screen, and push navigation on iPhone. On iOS 27.1+ the detail screen is fold-aware on iPhone Duo.
- **Errors:** shows a message when a search fails.

## Requirements
- iOS 17.0 or later, iPhone and iPad
- Xcode with the Swift 6 language mode (strict concurrency)
- No API key: the app uses GitHub's unauthenticated API, which allows a limited number of searches per minute

## Getting started
1. Clone the repo and open `SwiftUISampleApp/SwiftUISampleApp.xcodeproj`.
2. Choose the **SwiftUISampleApp** scheme and an iPhone or iPad simulator.
3. Run (⌘R).

Or build from the command line:
```sh
xcodebuild -project SwiftUISampleApp/SwiftUISampleApp.xcodeproj -scheme SwiftUISampleApp \
  -destination 'generic/platform=iOS Simulator' build
```

## Tests
- **Unit tests** (Swift Testing): networking and the image cache, all view models, the models and heatmap helpers, and rendering of every screen at compact and regular width.
- **UI tests** (XCTest): searching, results with avatars, errors and empty results, and the detail screen's states.

No test touches the network. UI tests launch the app with `-UITestStubNetwork`, which answers every request with canned data in Debug builds. Each suite must cover at least 80% of the app's code on its own.

Run them in Xcode with ⌘U, or:
```sh
xcodebuild test -project SwiftUISampleApp/SwiftUISampleApp.xcodeproj -scheme SwiftUISampleApp \
  -destination "id=$(scripts/pick-simulator.sh)" -resultBundlePath build/Tests.xcresult
scripts/check-coverage.sh build/Tests.xcresult
```
CI (GitHub Actions) runs `Unit tests` and `UI tests` as separate checks on every pull request, and both must pass to merge.

## How it works
UIKit app shell hosting SwiftUI views, with MVVM:

| Layer | Files |
|---|---|
| App shell | `AppDelegate`, `SceneDelegate`, `ViewController` (hosts `RepoView`) |
| Views | `Repo/View/`: `RepoView` (search), `RepoRow`, `AvatarView`, `RepoDetailView`, `CommitHeatmapView` (Swift Charts) |
| View models | `Repo/ViewModel/`: `RepoViewModel`, `RepoDetailViewModel`, `AvatarViewModel` |
| Models | `Repo/Model/`: `Codable` structs for repos, owners, licenses and commit weeks |
| Networking | `Network/NetworkManager.swift` (the only code that calls the network), `Network/UITestStubURLProtocol.swift` (canned responses for tests) |

`Repo/View/ViewHierarchy.md` and `Repo/Model/DataModels.md` describe the views and models in more detail.
