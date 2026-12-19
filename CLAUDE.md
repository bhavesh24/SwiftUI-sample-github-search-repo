# CLAUDE.md

iOS app that searches GitHub repositories via the [Search repositories API](https://docs.github.com/en/rest/search/search#search-repositories), lists the results with each owner's avatar, and shows a detail screen per repo with a commit-activity heatmap from the [commit activity API](https://docs.github.com/en/rest/metrics/statistics#get-the-last-year-of-commit-activity). It adapts to iPad and iPhone Duo.

## Build

- Xcode project: `SwiftUISampleApp/SwiftUISampleApp.xcodeproj`. Its shared scheme `SwiftUISampleApp` builds the app and runs both test targets.
- Don't add Swift packages or other third-party dependencies without asking.
- Build from the repo root:
  ```sh
  xcodebuild -project SwiftUISampleApp/SwiftUISampleApp.xcodeproj -scheme SwiftUISampleApp -destination 'generic/platform=iOS Simulator' build
  ```
  A successful build prints `BUILD SUCCEEDED` with no Swift warnings. The `appintentsmetadataprocessor ... no AppIntents.framework dependency` warning is expected and harmless.
- Language mode: **Swift 6** (`SWIFT_VERSION = 6.0`), so strict concurrency checking is on. Deployment target iOS 17.0, iPhone and iPad.

## Tests

- `SwiftUISampleAppTests`: unit tests written with Swift Testing (`import Testing`, `@Test`, `#expect`). They cover `NetworkManager` (search, commit activity and image cache), `RepoViewModel`, `RepoDetailViewModel`, `AvatarViewModel`, the models and heatmap helpers, `UITestStubURLProtocol`, and smoke-render the views at compact and regular width.
  - The tests never touch the network: `StubURLProtocol` answers each URL with a canned response (or a series of them, e.g. 202 then 200) and counts requests.
  - Each test uses unique URLs/keywords and its own cache directory, created with `NetworkManager(session:imageCacheDirectory:)`, so tests can run in parallel.
  - To call the synchronous `RepoViewModel.getRepos(keyword:)` from an async test, go through a non-async helper; otherwise the compiler picks the async overload.
- `SwiftUISampleAppUITests`: XCUITest end-to-end tests. They launch the app with `-UITestStubNetwork`, so every request is answered by `Network/UITestStubURLProtocol.swift` (compiled only in Debug). No network is needed. In this mode `NetworkManager.makeShared` uses a separate avatar cache, `tmp/UITestImageCache/`, which is emptied at every launch, so runs don't depend on earlier runs.
  - Search keywords with special responses: `error` (HTTP 500), `empty` (no results), `slow` (2s delay, shows the spinner), `shared-owner` (all rows share one avatar), `broken-avatar` (avatars return 404), `stats-pending` (the repos' commit activity always returns 202, so the detail screen ends at "Still calculating"), `stats-error` (commit activity returns 500), `stats-empty` (commit activity is an empty list, so the detail screen shows "No commits in the last year"). Any other keyword returns 10 repos named `stub/<keyword>-<n>`, each with a full set of detail fields and a year of sample commit activity.
  - They find avatars by accessibility identifier: `avatar.loaded` or `avatar.placeholder`, set in `AvatarView.swift`. Detail screen elements use `detail.*` identifiers (see `Repo/View/ViewHierarchy.md`).
  - They run on an iPhone, so code used only at regular width (iPad, open iPhone Duo) is covered by the unit tests' render tests, not by the UI suite.
- Run them (`scripts/pick-simulator.sh` picks an available iPhone simulator, the same way CI does):
  ```sh
  xcodebuild test -project SwiftUISampleApp/SwiftUISampleApp.xcodeproj -scheme SwiftUISampleApp \
    -destination "id=$(scripts/pick-simulator.sh)" -only-testing:SwiftUISampleAppTests \
    -resultBundlePath build/UnitTests.xcresult   # or SwiftUISampleAppUITests / build/UITests.xcresult
  ```
- Coverage: the scheme collects coverage for the app target only. Each suite on its own must keep **at least 80%** line coverage of the `SwiftUISampleApp.app` target. Check it with `scripts/check-coverage.sh <bundle>.xcresult 80`, which prints a per-file report and exits non-zero below the threshold. When you add code, add tests to both suites as needed rather than lowering the threshold.
- Make new code testable by injecting dependencies with production defaults, e.g. `AvatarViewModel(networkManager: .shared)`.

## CI

`.github/workflows/ci.yml` (GitHub Actions, `macos-26`, latest stable Xcode) runs on pushes to `develop`/`main`, on pull requests, and on manual dispatch. It has two parallel jobs:
- `unit-tests`: the unit tests and the 80% coverage gate.
- `ui-tests`: the UI tests and the 80% coverage gate.

Each job uploads its `.xcresult` and coverage report as artifacts, and writes a coverage table to the job summary. `scripts/pick-simulator.sh` picks the simulator, because runner images ship different device names.

## Git and pull requests

- Branch from `develop` as `feature/<name>` or `fix/<name>`, and open PRs against `develop`. A PreToolUse hook (`.claude/hooks/block-protected-branch.sh`) blocks commits and pushes on `develop`/`main`. On GitHub, the ruleset "Protect develop and main" also requires a PR with passing `Unit tests` and `UI tests` checks, and blocks force pushes and deletion.
- Commit subjects: imperative, sentence case, no trailing period, ≤72 chars (e.g. "Add stubbed UI tests and CI").
- Before opening a PR: build with no Swift warnings, run both test suites, and run `scripts/check-coverage.sh` on each result bundle.
- One logical change per PR.

## Adding files

The project does **not** use synchronized folders (`objectVersion = 56`). A new `.swift` file must be registered in `project.pbxproj` by hand, or it won't compile. Add four entries, copying an existing file's entries as a pattern (e.g. `RepoViewModel.swift`):
1. `PBXBuildFile`
2. `PBXFileReference`
3. a child in the right `PBXGroup`
4. an entry in that target's `PBXSourcesBuildPhase` (app, unit test or UI test target)

Use new unique 24-hex-digit IDs, then build to confirm.

## Architecture

UIKit shell hosting SwiftUI, with MVVM. `Repo/View/ViewHierarchy.md` and `Repo/Model/DataModels.md` describe the views and models in detail.

- `AppDelegate` / `SceneDelegate` / `Main.storyboard` launch `ViewController`, which embeds `RepoView` in a `UIHostingController`.
- `Repo/View/RepoView.swift` is the search screen, a `NavigationSplitView` (results | detail; push navigation at compact width). It owns `RepoViewModel`.
- `Repo/View/RepoRow.swift` is one result row. `Repo/View/AvatarView.swift` owns an `AvatarViewModel`.
- `Repo/View/RepoDetailView.swift` is the detail screen. It owns `RepoDetailViewModel` and shows `RepoInfoSections`, `CommitHeatmapView` (Swift Charts) and `CommitWeeksTable`. At compact width it's one `List`. At regular width it's two panes: `ArrangementView(.split)` on iOS 27.1+ (fold-aware on iPhone Duo), `RepoDetailColumns` before that. Choose layouts by size class and measured width, never by device or idiom.
- `Repo/ViewModel/RepoViewModel.swift` holds the search screen's state: keyword, results, loading flag, error message and the selected repo.
- `Repo/ViewModel/RepoDetailViewModel.swift` holds one repo's commit activity, retrying while GitHub answers 202.
- `Repo/ViewModel/AvatarViewModel.swift` holds one row's avatar image, which it loads, decodes and caches.
- `Repo/Model/` contains `Codable` structs (`RepoContainer`, `Repo`, `Owner`, `License`, `CommitWeek`), display helpers (`Repo+Display.swift`, `CommitActivity`), and Debug-only sample data for previews and tests (`RepoSampleData.swift`). Property names match the API's JSON keys (snake_case, e.g. `full_name`, `avatar_url`), and every field is optional.
- `Network/NetworkManager.swift` is the only place that talks to the network. Access it through `NetworkManager.shared`, a single shared instance.
  - `getData(queryParams:)` runs the repo search. `getCommitActivity(fullName:)` loads a repo's weekly commits (202 → `.computing`).
  - `makeShared(arguments:)` builds `shared`, and `makeDefaultSession(arguments:)` builds its `URLSession`. In Debug builds, the `-UITestStubNetwork` launch argument switches the session to `UITestStubURLProtocol`, which answers every request. It also switches the image cache to `tmp/UITestImageCache/`, which is emptied at launch. Release builds always use a plain default session and `tmp/ImageCache/`.
  - `loadImageData(url:)` and `download(url:toFile:)` handle images. They're cached on disk in `tmp/ImageCache/` and pruned at launch by `pruneImageCache()` (called from `AppDelegate`). Don't add a second image cache. See the code for naming, expiry and fallback details.

## Conventions

- Views never call `NetworkManager` directly. Network calls go through a view model.
- Give each view model state with its own lifetime. Screen state belongs in `RepoViewModel`. Per-row state belongs in a row-level view model, so that publishing it doesn't redraw the whole list. Don't fold avatar loading into `RepoViewModel`.
- View models are `@MainActor final class ...: ObservableObject` with `@Published` properties. Views own them with `@StateObject`.
- Use async/await rather than completion handlers. Start async work from views with `.task` / `.task(id:)` so it's cancelled automatically, and check `Task.isCancelled` before publishing results.
- Types shared across actors must be `Sendable` (e.g. `NetworkManager` is a `final class ... : Sendable`). Don't silence concurrency diagnostics with `@unchecked Sendable` or `nonisolated(unsafe)` unless you can explain why it's safe.
- Previews must not reach the network: use `NetworkManager.preview` (Debug only, answered by `UITestStubURLProtocol`) and the sample data. Device previews (iPhone Duo, iPad) use `PreviewProvider` with `.previewDevice`, because `#Preview` can't pick a device.
- Keep slow work off the main actor: disk reads, network calls and image decoding. For example, decode images with `UIImage.byPreparingThumbnail(ofSize:)`.
