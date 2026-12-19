//
//  ViewRenderingTests.swift
//  SwiftUISampleAppTests
//
//  Smoke tests that lay out each screen state, so view bodies are exercised in unit runs.
//  Rows use owners without avatar URLs, so nothing reaches the network.
//

import SwiftUI
import Testing
import UIKit
@testable import SwiftUISampleApp

@MainActor
struct ViewRenderingTests {

    @Test func rendersRowWithoutOwner() {
        let view = render(RepoRow(item: Repo(id: 1, full_name: "owner/repo")))
        #expect(view.bounds.width > 0)
    }

    @Test func rendersResultsList() {
        let viewModel = RepoViewModel()
        viewModel.repos = [Repo(id: 1, full_name: "a/one"), Repo(id: 2, full_name: "b/two")]

        let view = render(RepoView(repoViewModel: viewModel))

        #expect(view.bounds.width > 0)
    }

    @Test func rendersErrorAndLoadingStates() {
        let viewModel = RepoViewModel()
        viewModel.error = "Something went wrong"
        viewModel.isLoading = true

        let view = render(RepoView(repoViewModel: viewModel))

        #expect(view.bounds.width > 0)
    }

    @Test func viewControllerEmbedsRepoView() throws {
        let controller = ViewController()

        controller.loadViewIfNeeded()

        let hosting = try #require(controller.children.first as? UIHostingController<RepoView>)
        #expect(hosting.view.superview === controller.view)
        #expect(hosting.safeAreaRegions == [])
    }

    // MARK: - Detail screen

    /// An iPad-sized window with a regular horizontal size class.
    private static let wide = CGSize(width: 1366, height: 1024)

    @Test func rendersDetailAtCompactWidthInEveryState() {
        for state in Self.detailStates {
            let view = render(NavigationStack { RepoDetailView(repo: .sample, viewModel: viewModel(state)) })
            #expect(view.bounds.width > 0, "\(state)")
        }
    }

    @Test func rendersDetailAtRegularWidthInEveryState() {
        for state in Self.detailStates {
            let view = render(
                NavigationStack { RepoDetailView(repo: .sample, viewModel: viewModel(state)) }
                    .environment(\.horizontalSizeClass, .regular),
                size: Self.wide
            )
            #expect(view.bounds.width > 0, "\(state)")
        }
    }

    @Test func rendersDetailForARepoWithOnlyAName() {
        let view = render(NavigationStack { RepoDetailView(repo: .minimalSample, viewModel: viewModel(.loaded([]))) })
        #expect(view.bounds.width > 0)
    }

    /// Covers the layout used before iOS 27.1, which the iOS 27 simulators never pick.
    @Test func rendersTwoColumnFallback() {
        let view = render(
            RepoDetailColumns {
                List { RepoInfoSections(repo: .sample) }
            } trailing: {
                CommitWeeksTable(weeks: CommitWeek.sampleYear)
            },
            size: Self.wide
        )
        #expect(view.bounds.width > 0)
    }

    @Test func rendersHeatmapAndTablesAtEveryWidth() {
        for width in [320.0, 700.0, 1366.0] {
            let size = CGSize(width: width, height: 900)
            render(CommitHeatmapView(weeks: CommitWeek.sampleYear), size: size)
            render(CommitHeatmapView(weeks: []), size: size)
            render(CommitWeeksTable(weeks: CommitWeek.sampleYear), size: size)
            render(List { CommitWeekRows(weeks: CommitWeek.sampleYear) }, size: size)
        }
        #expect(CommitWeeksTable.minimumTableWidth < 700)
    }

    #if canImport(SwiftUI, _version: 8.1) // `ArrangementView` needs the iOS 27.1+ SDK.
    /// The weeks grid inside the iOS 27.1+ arrangement, where a `Table` used to hide its
    /// columns on iPhone Duo.
    @Test func rendersWeeksGridInsideArrangementView() {
        guard #available(iOS 27.1, *) else { return }
        for size in [Self.wide, CGSize(width: 527, height: 1100), CGSize(width: 867, height: 527)] {
            let view = render(
                ArrangementView {
                    List { RepoInfoSections(repo: .sample) }
                } secondary: {
                    CommitWeeksTable(weeks: CommitWeek.sampleYear)
                }
                .arrangementViewStyle(.split),
                size: size
            )
            #expect(view.bounds.width > 0, "\(size)")
        }
    }
    #endif

    @Test func rendersActivityStatusViews() {
        for state in Self.detailStates {
            render(ActivityStatusView(state: state, reloadCount: .constant(0)))
        }
    }

    @Test func rendersLargeAvatar() {
        let view = render(AvatarView(urlString: nil, size: 64))
        #expect(view.bounds.width > 0)
    }

    @Test func rendersSplitViewWithASelectedRepo() {
        let viewModel = RepoViewModel(networkManager: .preview)
        viewModel.repos = Repo.sampleList
        viewModel.selectedRepo = .sample

        render(RepoView(repoViewModel: viewModel).environment(\.horizontalSizeClass, .regular), size: Self.wide)
        let view = render(RepoView(repoViewModel: RepoViewModel(networkManager: .preview)), size: Self.wide)

        #expect(view.bounds.width > 0)
    }

    @Test func rendersDevicePreviews() {
        render(RepoDetailView_Previews.previews, size: Self.wide)
        render(RepoView_Previews.previews, size: Self.wide)
        #expect(RepoDetailView_Previews.devices.contains("iPhone Duo"))
    }

    private static let detailStates: [RepoDetailViewModel.State] = [
        .idle, .loading, .loaded(CommitWeek.sampleYear), .loaded([]), .computing, .failed("Something went wrong"),
    ]

    /// A view model already in `state` for `Repo.sample`. It uses the preview network
    /// manager, so a load started by the view never reaches the network.
    private func viewModel(_ state: RepoDetailViewModel.State) -> RepoDetailViewModel {
        RepoDetailViewModel(networkManager: .preview, retryDelay: .zero, state: state, fullName: Repo.sample.full_name)
    }

    // MARK: - Helpers

    /// Hosts `view` in an on-screen window of `size` and lays it out.
    @discardableResult
    private func render(_ view: some View, size: CGSize = CGSize(width: 390, height: 844)) -> UIView {
        let hosting = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        hosting.view.setNeedsLayout()
        hosting.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        window.isHidden = true
        return hosting.view
    }
}
