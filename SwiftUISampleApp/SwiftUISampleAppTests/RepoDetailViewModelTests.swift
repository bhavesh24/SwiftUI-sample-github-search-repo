//
//  RepoDetailViewModelTests.swift
//  SwiftUISampleAppTests
//

import Foundation
import Testing
@testable import SwiftUISampleApp

/// Tests for the detail screen's commit activity loading. Each test uses a unique repo
/// name answered by `StubURLProtocol`, and no retry delay, so tests are fast and independent.
@MainActor
final class RepoDetailViewModelTests {
    let cacheDirectory: URL
    let manager: NetworkManager

    init() {
        cacheDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RepoDetailViewModelTests-\(UUID().uuidString)", isDirectory: true)
        manager = NetworkManager(session: StubURLProtocol.makeSession(), imageCacheDirectory: cacheDirectory)
    }

    deinit {
        try? FileManager.default.removeItem(at: cacheDirectory)
    }

    @Test func startsIdle() {
        let viewModel = makeViewModel()

        #expect(viewModel.state == .idle)
        #expect(viewModel.fullName == nil)
    }

    @Test func loadsWeeks() async throws {
        let (fullName, url) = try stubActivity([.success(data: Self.weeksJSON)])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .loaded(Self.weeks))
        #expect(viewModel.fullName == fullName)
        #expect(StubURLProtocol.requestCount(for: url) == 1)
    }

    @Test func noContentLoadsNoWeeks() async throws {
        let (fullName, _) = try stubActivity([.success(statusCode: 204, data: Data())])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .loaded([]))
    }

    @Test func retriesWhileGitHubIsComputing() async throws {
        let (fullName, url) = try stubActivity([
            .success(statusCode: 202, data: Data("{}".utf8)),
            .success(data: Self.weeksJSON),
        ])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .loaded(Self.weeks))
        #expect(StubURLProtocol.requestCount(for: url) == 2)
    }

    @Test func givesUpAfterMaxAttempts() async throws {
        let (fullName, url) = try stubActivity([.success(statusCode: 202, data: Data("{}".utf8))])
        let viewModel = makeViewModel(maxAttempts: 3)

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .computing)
        #expect(StubURLProtocol.requestCount(for: url) == 3)
    }

    @Test func serverErrorFails() async throws {
        let (fullName, _) = try stubActivity([.success(statusCode: 500, data: Data())])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .failed(NetworkError.invalidResponse(nil, nil).description))
    }

    @Test func transportErrorFails() async throws {
        let (fullName, _) = try stubActivity([.failure(.notConnectedToInternet)])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        guard case .failed(let message) = viewModel.state else {
            Issue.record("expected a failure, got \(viewModel.state)")
            return
        }
        #expect(!message.isEmpty)
    }

    @Test func malformedBodyFails() async throws {
        let (fullName, _) = try stubActivity([.success(data: Data("not json".utf8))])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)

        guard case .failed = viewModel.state else {
            Issue.record("expected a failure, got \(viewModel.state)")
            return
        }
    }

    @Test func missingNameFailsWithoutRequesting() async {
        let viewModel = makeViewModel()

        await viewModel.load(fullName: nil)
        #expect(viewModel.state == .failed("Commit activity isn't available for this repository."))

        await viewModel.load(fullName: "")
        #expect(viewModel.fullName == nil)
    }

    @Test func doesNotReloadALoadedRepo() async throws {
        let (fullName, url) = try stubActivity([.success(data: Self.weeksJSON)])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: fullName)
        await viewModel.load(fullName: fullName)

        #expect(StubURLProtocol.requestCount(for: url) == 1)
    }

    @Test func preloadedStateSkipsTheRequest() async throws {
        let (fullName, url) = try stubActivity([.success(data: Self.weeksJSON)])
        let viewModel = RepoDetailViewModel(networkManager: manager, state: .loaded(Self.weeks), fullName: fullName)

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .loaded(Self.weeks))
        #expect(StubURLProtocol.requestCount(for: url) == 0)
    }

    @Test func retryAfterFailureLoadsAgain() async throws {
        let (fullName, url) = try stubActivity([
            .success(statusCode: 500, data: Data()),
            .success(data: Self.weeksJSON),
        ])
        let viewModel = makeViewModel()
        await viewModel.load(fullName: fullName)
        #expect(viewModel.state != .loaded(Self.weeks))

        await viewModel.load(fullName: fullName)

        #expect(viewModel.state == .loaded(Self.weeks))
        #expect(StubURLProtocol.requestCount(for: url) == 2)
    }

    @Test func loadingAnotherRepoReplacesTheState() async throws {
        let (first, _) = try stubActivity([.success(data: Self.weeksJSON)])
        let (second, _) = try stubActivity([.success(statusCode: 204, data: Data())])
        let viewModel = makeViewModel()

        await viewModel.load(fullName: first)
        await viewModel.load(fullName: second)

        #expect(viewModel.fullName == second)
        #expect(viewModel.state == .loaded([]))
    }

    @Test func cancellingWhileWaitingToRetryStopsLoading() async throws {
        let (fullName, url) = try stubActivity([.success(statusCode: 202, data: Data("{}".utf8))])
        let viewModel = makeViewModel(retryDelay: .seconds(30), maxAttempts: 3)

        let task = Task { await viewModel.load(fullName: fullName) }
        // Wait for the first request, then cancel during the 30-second wait.
        while StubURLProtocol.requestCount(for: url) == 0 {
            await Task.yield()
        }
        task.cancel()
        await task.value

        #expect(viewModel.state == .loading, "a cancelled load publishes nothing more")
        #expect(StubURLProtocol.requestCount(for: url) == 1)
    }

    // MARK: - Helpers

    private func makeViewModel(retryDelay: Duration = .zero, maxAttempts: Int = 3) -> RepoDetailViewModel {
        RepoDetailViewModel(networkManager: manager, retryDelay: retryDelay, maxAttempts: maxAttempts)
    }

    /// Stubs the commit activity URL of a fresh unique repo and returns its name and URL.
    private func stubActivity(_ stubs: [StubURLProtocol.Stub]) throws -> (String, URL) {
        let fullName = "test/\(UUID().uuidString)"
        let url = try #require(NetworkManager.commitActivityURL(fullName: fullName))
        StubURLProtocol.stub(url, with: stubs)
        return (fullName, url)
    }

    static let weeks = [
        CommitWeek(week: 1_765_670_400, total: 3, days: [0, 1, 2, 0, 0, 0, 0]),
        CommitWeek(week: 1_766_275_200, total: 1, days: [0, 0, 0, 0, 0, 1, 0]),
    ]

    static var weeksJSON: Data {
        (try? JSONEncoder().encode(weeks)) ?? Data()
    }
}
