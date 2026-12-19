//
//  RepoDetailView.swift
//  SwiftUISampleApp
//
//  The detail screen for one repo: its information and a year of commit activity.
//  At compact width it's one scrolling list. At regular width (iPad, the open iPhone Duo)
//  the information and the activity get a pane each, laid out around the Duo's fold.
//

import SwiftUI

struct RepoDetailView: View {
    let repo: Repo
    @StateObject private var viewModel: RepoDetailViewModel
    /// Bumped by Retry to restart the load task.
    @State private var reloadCount = 0
    @State private var showsTable = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    init(repo: Repo, viewModel: @autoclosure @escaping () -> RepoDetailViewModel = RepoDetailViewModel()) {
        self.repo = repo
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                wideLayout
            } else {
                compactLayout
            }
        }
        .navigationTitle(repo.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = repo.htmlURL {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: url) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .task(id: reloadCount) {
            await viewModel.load(fullName: repo.full_name)
        }
    }

    // MARK: - Compact width

    private var compactLayout: some View {
        List {
            RepoInfoSections(repo: repo)
            Section("Commit activity") {
                compactActivity
            }
        }
    }

    @ViewBuilder
    private var compactActivity: some View {
        if let weeks = loadedWeeks {
            CommitHeatmapView(weeks: weeks)
            Toggle("Show as table", isOn: $showsTable)
            if showsTable {
                CommitWeekRows(weeks: weeks)
            }
        } else {
            ActivityStatusView(state: viewModel.state, reloadCount: $reloadCount)
        }
    }

    // MARK: - Regular width

    @ViewBuilder
    private var wideLayout: some View {
        // `ArrangementView` exists only in the iOS 27.1+ SDK (SwiftUI 8.1+). The compile-time
        // check lets older Xcodes, such as CI's, build the fallback; `#available` picks at runtime.
        #if canImport(SwiftUI, _version: 8.1)
        if #available(iOS 27.1, *) {
            // Splits into two panes and keeps each on its own side of the iPhone Duo's fold.
            ArrangementView {
                infoPane
            } secondary: {
                activityPane
            }
            .arrangementViewStyle(.split)
        } else {
            columnsLayout
        }
        #else
        columnsLayout
        #endif
    }

    private var columnsLayout: some View {
        RepoDetailColumns {
            infoPane
        } trailing: {
            activityPane
        }
    }

    private var infoPane: some View {
        List {
            RepoInfoSections(repo: repo)
        }
    }

    @ViewBuilder
    private var activityPane: some View {
        if let weeks = loadedWeeks {
            VStack(spacing: 0) {
                CommitHeatmapView(weeks: weeks)
                    .padding()
                Divider()
                CommitWeeksTable(weeks: weeks)
            }
        } else {
            ActivityStatusView(state: viewModel.state, reloadCount: $reloadCount)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Helpers

    /// The weeks to draw, or `nil` while there's nothing to draw.
    private var loadedWeeks: [CommitWeek]? {
        if case .loaded(let weeks) = viewModel.state, !weeks.isEmpty {
            return weeks
        }
        return nil
    }
}

/// Two panes of equal width side by side. Used at regular width before iOS 27.1, which
/// has no `ArrangementView`. Equal widths divide evenly at an iPhone Duo's fold.
struct RepoDetailColumns<Leading: View, Trailing: View>: View {
    private let leading: Leading
    private let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            trailing
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// What the activity area shows when there's no heatmap to draw.
struct ActivityStatusView: View {
    let state: RepoDetailViewModel.State
    /// Incremented by "Try again"; the detail view reloads when it changes.
    @Binding var reloadCount: Int

    var body: some View {
        switch state {
        case .idle, .loading:
            ProgressView("Loading commit activity…")
                .frame(maxWidth: .infinity)
                .padding()
        case .loaded:
            ContentUnavailableView(
                "No commits in the last year",
                systemImage: "calendar",
                description: Text("This repository has no commit activity to show.")
            )
        case .computing:
            ContentUnavailableView {
                Label("Still calculating", systemImage: "hourglass")
            } description: {
                Text("GitHub is still computing this repository's statistics. Try again in a moment.")
            } actions: {
                Button("Try again") { reloadCount += 1 }
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't load commit activity", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { reloadCount += 1 }
            }
        }
    }
}

// MARK: - Previews

#if DEBUG
extension NetworkManager {
    /// Answers every request with `UITestStubURLProtocol`'s canned responses, so previews
    /// never reach the network.
    static let preview = NetworkManager(
        session: makeDefaultSession(arguments: [UITestStubURLProtocol.launchArgument]),
        imageCacheDirectory: FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewImageCache", isDirectory: true)
    )
}

extension RepoDetailViewModel {
    /// A view model that already has `weeks` for `repo`, so the preview draws at once.
    static func preview(repo: Repo = .sample, weeks: [CommitWeek] = CommitWeek.sampleYear) -> RepoDetailViewModel {
        RepoDetailViewModel(networkManager: .preview, state: .loaded(weeks), fullName: repo.full_name)
    }
}

/// Device-specific previews. `#Preview` can't pick a device, so these use `PreviewProvider`.
/// In the canvas, choose Variants > Display Variants to see both iPhone Duo displays.
struct RepoDetailView_Previews: PreviewProvider {
    static let devices = ["iPhone Duo", "iPad Pro 13-inch (M5)"]

    static var previews: some View {
        ForEach(devices, id: \.self) { device in
            NavigationStack {
                RepoDetailView(repo: .sample, viewModel: .preview())
            }
            .previewDevice(PreviewDevice(rawValue: device))
            .previewDisplayName(device)
        }

        NavigationStack {
            // The stub answers 202 for "stats-pending" repos, so this ends at "Still calculating".
            RepoDetailView(
                repo: Repo(id: 2, name: "stats-pending-1", full_name: "stub/stats-pending-1"),
                viewModel: RepoDetailViewModel(networkManager: .preview, retryDelay: .zero)
            )
        }
        .previewDevice(PreviewDevice(rawValue: "iPhone Duo"))
        .previewDisplayName("Still calculating")
    }
}
#endif
