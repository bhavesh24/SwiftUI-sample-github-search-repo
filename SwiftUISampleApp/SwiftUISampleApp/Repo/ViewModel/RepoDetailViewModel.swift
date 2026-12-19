//
//  RepoDetailViewModel.swift
//  SwiftUISampleApp
//

import Foundation

/// The detail screen's state: one repo's commit activity, which it loads from GitHub.
/// The repo's other fields come from the search result and need no loading.
@MainActor final class RepoDetailViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded([CommitWeek])
        /// GitHub was still computing the statistics after every retry.
        case computing
        case failed(String)
    }

    @Published private(set) var state: State

    /// The repo whose activity `state` describes.
    private(set) var fullName: String?

    private let networkManager: NetworkManager
    private let retryDelay: Duration
    private let maxAttempts: Int

    /// - Parameters:
    ///   - retryDelay: Wait between attempts while GitHub is still computing the statistics.
    ///   - maxAttempts: Requests to make before giving up with `.computing`.
    ///   - state, fullName: A starting state, so previews can show data without loading it.
    init(
        networkManager: NetworkManager = .shared,
        retryDelay: Duration = .seconds(2),
        maxAttempts: Int = 3,
        state: State = .idle,
        fullName: String? = nil
    ) {
        self.networkManager = networkManager
        self.retryDelay = retryDelay
        self.maxAttempts = max(1, maxAttempts)
        self.state = state
        self.fullName = fullName
    }

    /// Loads the commit activity for `fullName` ("owner/repo"), retrying while GitHub is
    /// still computing it. Does nothing if that repo's activity is already loaded.
    func load(fullName: String?) async {
        guard let fullName, !fullName.isEmpty else {
            state = .failed("Commit activity isn't available for this repository.")
            return
        }
        if fullName == self.fullName, case .loaded = state { return }

        self.fullName = fullName
        state = .loading

        for attempt in 1...maxAttempts {
            do {
                let result = try await networkManager.getCommitActivity(fullName: fullName)
                guard !Task.isCancelled else { return }
                switch result {
                case .ready(let weeks):
                    state = .loaded(weeks)
                    return
                case .computing:
                    if attempt < maxAttempts {
                        // Throws CancellationError if the view goes away while waiting.
                        try await Task.sleep(for: retryDelay)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed((error as? NetworkError)?.description ?? error.localizedDescription)
                return
            }
        }
        state = .computing
    }
}
