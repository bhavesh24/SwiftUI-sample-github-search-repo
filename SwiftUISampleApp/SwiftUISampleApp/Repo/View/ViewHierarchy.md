# View hierarchy

The app is a UIKit shell that hosts a SwiftUI search screen and a repo detail screen.
It follows MVVM: each level of the view tree that owns state has its own view model.

```
AppDelegate → SceneDelegate → Main.storyboard
 └── ViewController (UIKit)
      └── UIHostingController
           └── RepoView                              @StateObject RepoViewModel
                └── NavigationSplitView  (.searchable, .onSubmit(of: .search))
                     ├── sidebar: ZStack
                     │    ├── List(selection: selectedRepo) → ForEach(repos)   (no error)
                     │    │     └── NavigationLink(value: repo) → RepoRow
                     │    │          └── HStack
                     │    │               ├── AvatarView     @StateObject AvatarViewModel
                     │    │               └── Text(full_name)
                     │    ├── Text("We are facing some issues")                (error)
                     │    └── loading overlay (dimming + ProgressView)          (isLoading)
                     └── detail: RepoDetailView(repo:).id(repo.id)               (a repo is selected)
                          │         @StateObject RepoDetailViewModel
                          │      or ContentUnavailableView("Select a repository")
                          ├── compact width: List
                          │    ├── RepoInfoSections   (header, badges, stats, About, Dates, Links)
                          │    └── Section("Commit activity")
                          │         ├── CommitHeatmapView
                          │         ├── Toggle("Show as table") → CommitWeekRows
                          │         └── or ActivityStatusView  (loading / still calculating / error / empty)
                          └── regular width:
                               ├── iOS 27.1+: ArrangementView(.split)  { info pane } secondary: { activity pane }
                               └── earlier:   RepoDetailColumns         { info pane } trailing:  { activity pane }
                                    info pane     = List { RepoInfoSections }
                                    activity pane = CommitHeatmapView + CommitWeeksTable
                                                    (or ActivityStatusView)
```

| Layer | Type | File | Owns |
|---|---|---|---|
| UIKit host | `ViewController` | [`ViewController.swift`](../../ViewController.swift) | The `UIHostingController` |
| Search screen | `RepoView` | [`RepoView.swift`](RepoView.swift) | `RepoViewModel` |
| Row | `RepoRow` | [`RepoRow.swift`](RepoRow.swift) | Nothing (stateless) |
| Avatar | `AvatarView` | [`AvatarView.swift`](AvatarView.swift) | `AvatarViewModel` |
| Detail screen | `RepoDetailView` | [`RepoDetailView.swift`](RepoDetailView.swift) | `RepoDetailViewModel` |
| Repo information | `RepoInfoSections` | [`RepoInfoSections.swift`](RepoInfoSections.swift) | Nothing (reads `Repo`) |
| Heatmap | `CommitHeatmapView` | [`CommitHeatmapView.swift`](CommitHeatmapView.swift) | Its scroll and selection state |
| Weekly table | `CommitWeeksTable`, `CommitWeekRows` | [`CommitWeeksTable.swift`](CommitWeeksTable.swift) | Nothing |

## 1. `ViewController`: the UIKit shell

`Main.storyboard` launches `ViewController`. In `viewDidLoad` it:

1. Wraps `RepoView()` in a `UIHostingController`.
2. Sets `safeAreaRegions = []` (iOS 16.4+), so the hosting controller doesn't add
   safe-area insets on top of the ones SwiftUI already handles.
3. Adds it as a child view controller and pins its view to all four edges
   with Auto Layout.

Everything below this point is SwiftUI.

## 2. `RepoView`: the search screen

`RepoView` owns the screen's state through
`@StateObject var repoViewModel = RepoViewModel()`.

- **Navigation:** a `NavigationSplitView`. On iPad and the open iPhone Duo the
  results (sidebar, inline title "Repos") and the selected repo's details sit side
  by side. On iPhone and the closed iPhone Duo it collapses to push navigation.
  Rows are `NavigationLink(value: repo)` inside `List(selection:)`, bound to
  `repoViewModel.selectedRepo`. The detail column shows
  `RepoDetailView(repo:).id(repo.id)`, so each repo starts with fresh detail
  state, or `ContentUnavailableView` when nothing is selected.
- **Search:** `.searchable(text: $repoViewModel.keyword)` binds the search bar
  to the view model. `.onSubmit(of: .search)` calls `getRepos(keyword:)`, so a
  search runs only when the user presses Return. There's no search-as-you-type.
- **Content** (bottom layer of the `ZStack`):
  - If `error` is empty: a `List` of `RepoRow`s, with the top scroll-content
    margin set to 0.
  - Otherwise: a centered "We are facing some issues" message. The actual error
    text isn't shown to the user.
- **Loading overlay** (top layer): while `isLoading` is true, a 10% black
  dimming layer covers the content, with a large circular `ProgressView` on top.

## 3. `RepoRow`: one result

`RepoRow` is stateless. It takes a `Repo` and lays out an `HStack(spacing: 12)`
with `AvatarView(urlString: item.owner?.avatar_url)` and `Text(item.full_name ?? "")`.

## 4. `AvatarView`: the owner's avatar

Owns one `AvatarViewModel` per avatar. Rows use it at 32pt and the detail header
at 64pt. It asks for `size × 3` pixels, so the image is sharp at every display scale.

- **Display:** the loaded `UIImage` (`resizable().scaledToFill()`), or the
  `person.crop.circle.fill` SF Symbol in `.secondary` as a placeholder. Either
  way it's a circle of the given size.
- **Loading:** `.task(id: urlString)` calls `viewModel.loadImage(from:)`.
  SwiftUI cancels the task when the row goes off screen and restarts it if the
  URL changes (for example, when the list reuses the row).
- **Accessibility:** a single element labelled "Owner avatar". Its identifier is
  `avatar.placeholder` or `avatar.loaded`, which the UI tests use to check
  loading.

## 5. `RepoDetailView`: the detail screen

Shows one repo's information (from the search result) and its commit activity for
the last year (loaded by `RepoDetailViewModel`). Layout choices use only
`horizontalSizeClass` and measured widths, never the device type, so the screen
works at any window size: iPad Split View and Stage Manager, and every iPhone Duo pose.

- **Compact width** (iPhone, closed iPhone Duo, narrow iPad windows): one `List`
  with the information sections, then a "Commit activity" section.
- **Regular width** (iPad, open iPhone Duo): two panes, the information on one side
  and the activity on the other.
  - **iOS 27.1 and later:** `ArrangementView` with `.split`. It splits side by
    side in landscape and top/bottom in portrait, and moves each pane to its own
    side of the iPhone Duo's fold when the device is partly open.
  - **Earlier iOS:** `RepoDetailColumns`, two equal-width columns. Equal widths
    divide evenly at the fold.
  - Each pane scrolls on its own. An `ArrangementView` must not sit inside a
    scroll view.
- **Toolbar:** a `ShareLink` for the repo's GitHub page (title + symbol, so it
  works in the iPhone Duo's vertical toolbar).
- **Retry:** "Try again" increments `reloadCount`, which restarts
  `.task(id: reloadCount)`.

### `RepoInfoSections`

`List` sections built from `Repo` fields (see
[`DataModels.md`](../Model/DataModels.md)). Rows for missing values are hidden.

- **Header:** 64pt avatar, `full_name`, owner login and type, description.
- **Badges:** visibility, archived, fork, template.
- **Stats:** a two-column `Grid` (stars, forks, open issues & PRs, size).
  Watchers are left out, because the search API repeats the star count there.
- **About:** language, license, default branch, topics.
- **Dates:** last push, updated, created, in relative format.
- **Links:** GitHub, homepage, owner, and selectable clone URLs.

### `CommitHeatmapView`

Swift Charts `RectangleMark`s, 52 weeks × 7 days. Both axes use numeric positions,
so columns line up with GitHub's UTC weeks in any time zone. Color is one blue hue
from light to dark (the `HeatmapLevel0…4` asset colors, with separate dark-mode
values), with a neutral gray for days without commits. Each mark has an
accessibility label and value. The chart scrolls horizontally when the 52 weeks
don't fit (`visibleWeeks(forWidth:weekCount:)`), starts at the latest week, and
shows a selected week's total below it.

### `CommitWeeksTable` and `CommitWeekRows`

The heatmap's data as text, newest week first. A pane can be narrow even on a large
screen, so `CommitWeeksTable` measures the width it's offered (not its content, which
would flip between layouts at the threshold). At `minimumTableWidth` or more it shows
a `Grid` with every column (week, total, Sun–Sat) and a header row. Below that it
shows `CommitWeekRows`, one row per week. At compact width the rows are behind the
"Show as table" toggle.

It uses `Grid`, not `Table`: a `Table` decides for itself when to hide every column
after the first, and inside `ArrangementView` on iPhone Duo it does so even with room
to spare and a regular size class. Each day cell has a VoiceOver label with the
weekday's full name.

## View models

All three are `@MainActor final class ...: ObservableObject` with `@Published`
properties, owned by their view through `@StateObject`. All take a
`NetworkManager` that defaults to `.shared`, so tests can pass in a stubbed one.
`RepoView` hands its view model's `networkManager` to `RepoDetailViewModel`, so a
stubbed manager covers the whole app.

### `RepoViewModel`: screen state

[`../ViewModel/RepoViewModel.swift`](../ViewModel/RepoViewModel.swift)

| Property | Type | Drives |
|---|---|---|
| `keyword` | `String` | The search bar text (two-way binding) |
| `repos` | `[Repo]` | The `List` rows |
| `error` | `String` | List vs. error message (`isEmpty` check) |
| `isLoading` | `Bool` | The loading overlay |
| `selectedRepo` | `Repo?` | The detail column. Cleared when a new search doesn't list it, on errors, and for an empty keyword |

Search flow:

1. `getRepos(keyword:)` (synchronous) cancels any search still running and
   starts a new `Task`, kept in `loadTask` so tests can await it.
2. `getRepos(keyword:) async`:
   - An empty keyword clears `repos` and `error` and returns.
   - Otherwise it sets `isLoading`, calls `NetworkManager.getData(queryParams:)`,
     decodes a `RepoContainer`, and publishes `items`, or sets `error` if the
     request or decoding fails.
   - It checks `Task.isCancelled` before publishing, so a cancelled search can't
     overwrite a newer one.

### `RepoDetailViewModel`: detail state

[`../ViewModel/RepoDetailViewModel.swift`](../ViewModel/RepoDetailViewModel.swift)

It publishes `state`: `idle`, `loading`, `loaded([CommitWeek])`, `computing` or
`failed(String)`. `load(fullName:)`:

1. Fails at once if the repo has no `full_name`, and does nothing if that repo is
   already loaded. Previews start in `.loaded` this way.
2. Calls `NetworkManager.getCommitActivity(fullName:)`. GitHub answers **202**
   while it's still computing the statistics. The view model then waits
   `retryDelay` (2s) and tries again, up to `maxAttempts` (3) requests, and ends in
   `.computing` ("Still calculating").
3. Checks `Task.isCancelled` before publishing. `Task.sleep` throws when the task
   is cancelled, so leaving the screen stops the retries.

### `AvatarViewModel`: per-avatar state

[`../ViewModel/AvatarViewModel.swift`](../ViewModel/AvatarViewModel.swift)

It publishes a single `image: UIImage?`. `loadImage(from:)`:

1. Returns early if this URL is already showing.
2. Clears the old image right away, so a reused row never shows the wrong avatar.
3. Adds `s=<pixelSize>` to the URL (96 by default: 32pt at @3x) so GitHub sends
   a small image.
4. Fetches the bytes with `NetworkManager.loadImageData(url:)`, which uses the
   on-disk image cache.
5. Decodes off the main thread with `byPreparingThumbnail(ofSize:)`.
6. Publishes only if the task wasn't cancelled and the URL hasn't changed.

Cancellations are ignored. Other failures are logged with `os.Logger`, and the
placeholder stays.

## Rules behind this structure

- **Views never call `NetworkManager` directly.** All network work goes through
  a view model.
- **State lives at the level that owns it.** Avatar state stays in
  `AvatarViewModel`, not `RepoViewModel`, so one avatar finishing doesn't redraw
  the whole list. Commit activity stays in `RepoDetailViewModel`, and the
  selection, which is screen state, in `RepoViewModel`.
- **Layouts adapt to the space they get,** using size classes and measured widths.
  No device or idiom checks, so the app keeps working as windows resize.
- **Views start async work with `.task` / `.task(id:)`**, so it's cancelled
  automatically, and view models check `Task.isCancelled` before publishing.
- **Slow work stays off the main actor:** network calls, disk reads and image
  decoding.

## Testing hooks

| Hook | Where | Used by |
|---|---|---|
| `avatar.loaded` / `avatar.placeholder` identifiers | `AvatarView` | `RepoSearchUITests` |
| `detail.header`, `detail.stars`, `detail.forks`, `detail.issues`, `detail.heatmap`, `detail.commitTotal`, `detail.weeksTable` identifiers | Detail views | `RepoDetailUITests` |
| `RepoViewModel.loadTask` | `RepoViewModel` | `RepoViewModelTests` (await a search) |
| `networkManager:` init parameter | All view models | Unit tests with `StubURLProtocol` |
| `RepoDetailViewModel(retryDelay:maxAttempts:state:fullName:)` | `RepoDetailViewModel` | Fast retry tests; previews that start loaded |
| `RepoDetailColumns` (internal) | `RepoDetailView.swift` | `ViewRenderingTests` covers the pre-iOS 27.1 layout directly |
| `NetworkManager.preview`, `Repo.sample`, `CommitWeek.sampleYear` (Debug only) | `RepoDetailView.swift`, `RepoSampleData.swift` | Previews and unit tests, with no network |
| `#Preview` blocks | `RepoView`, `RepoRow`, `RepoInfoSections`, `CommitHeatmapView`, `CommitWeeksTable` | Xcode previews |
| `PreviewProvider`s for iPhone Duo and iPad Pro 13-inch (M5) | `RepoDetailView_Previews`, `RepoView_Previews` | Xcode previews. Use Variants > Display Variants for both Duo displays |

See also: [Data models](../Model/DataModels.md).
