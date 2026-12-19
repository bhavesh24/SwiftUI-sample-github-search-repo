//
//  UITestStubURLProtocol.swift
//  SwiftUISampleApp
//
//  Debug-only canned network responses for UI tests. UI tests launch the app with
//  `launchArgument`, and `NetworkManager.makeDefaultSession` routes every request here,
//  so the tests never touch the live GitHub API.
//

#if DEBUG
import UIKit

final class UITestStubURLProtocol: URLProtocol {
    static let launchArgument = "-UITestStubNetwork"

    /// The image cache used in stub mode, kept apart from the real `ImageCache` and emptied
    /// at every launch by `NetworkManager.makeShared`.
    static let imageCacheDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("UITestImageCache", isDirectory: true)

    static let avatarHost = "avatars.stub"
    static let brokenAvatarHost = "avatars-broken.stub"
    static let resultCount = 10
    static let slowDelay: TimeInterval = 2

    /// Search keywords with special behavior. Any other keyword returns `resultCount`
    /// repos named `stub/<keyword>-<n>`, each with its own avatar.
    enum Keyword {
        static let error = "error"
        static let empty = "empty"
        static let slow = "slow"
        static let sharedOwner = "shared-owner"
        static let brokenAvatar = "broken-avatar"
        /// Commit activity for these repos is always still being computed (HTTP 202).
        static let statsPending = "stats-pending"
        /// Commit activity for these repos fails with HTTP 500.
        static let statsError = "stats-error"
        /// These repos had no commits in the last year: their commit activity is an empty list.
        static let statsEmpty = "stats-empty"
    }

    struct Response: Sendable {
        var statusCode: Int
        var data: Data
        var delay: TimeInterval = 0
    }

    // MARK: - Responses

    static func response(for url: URL) -> Response {
        switch url.host {
        case avatarHost:
            return Response(statusCode: 200, data: avatarPNGData())
        case brokenAvatarHost:
            return Response(statusCode: 404, data: Data("Not Found".utf8))
        default:
            break
        }

        if let response = commitActivityResponse(for: url) {
            return response
        }

        guard url.absoluteString.hasPrefix(NetworkConstants.baseUrl) else {
            return Response(statusCode: 404, data: Data("Not Found".utf8))
        }
        let keyword = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == QueryParams.searchKey }?.value ?? ""

        switch keyword {
        case Keyword.error:
            return Response(statusCode: 500, data: Data(#"{"message":"Stubbed server error"}"#.utf8))
        case Keyword.empty:
            return Response(statusCode: 200, data: searchResultsData(repos: []))
        case Keyword.slow:
            return Response(statusCode: 200, data: searchResultsData(repos: repos(for: keyword)), delay: slowDelay)
        default:
            return Response(statusCode: 200, data: searchResultsData(repos: repos(for: keyword)))
        }
    }

    /// Answers `/repos/<owner>/<name>/stats/commit_activity`, or returns `nil` for other URLs.
    /// Repos whose name contains a stats keyword get that keyword's response; the rest get
    /// a year of sample weeks.
    static func commitActivityResponse(for url: URL) -> Response? {
        guard url.absoluteString.hasPrefix(NetworkConstants.apiBaseUrl + "/repos/"),
              url.path.hasSuffix("/stats/commit_activity") else { return nil }
        if url.path.contains(Keyword.statsPending) {
            return Response(statusCode: 202, data: Data("{}".utf8))
        }
        if url.path.contains(Keyword.statsError) {
            return Response(statusCode: 500, data: Data(#"{"message":"Stubbed server error"}"#.utf8))
        }
        if url.path.contains(Keyword.statsEmpty) {
            return Response(statusCode: 200, data: Data("[]".utf8))
        }
        let weeks = (try? JSONEncoder().encode(CommitWeek.sampleYear)) ?? Data("[]".utf8)
        return Response(statusCode: 200, data: weeks)
    }

    static func repos(for keyword: String) -> [Repo] {
        (1 ... resultCount).map { number in
            let avatarURL = switch keyword {
            case Keyword.sharedOwner: "https://\(avatarHost)/u/shared"
            case Keyword.brokenAvatar: "https://\(brokenAvatarHost)/u/\(number)"
            default: "https://\(avatarHost)/u/\(number)"
            }
            let name = "\(keyword)-\(number)"
            return Repo(
                id: number,
                name: name,
                full_name: "stub/\(name)",
                owner: owner(login: "stub-owner-\(number)", avatarURL: avatarURL),
                html_url: "https://github.com/stub/\(name)",
                description: "Stub repository number \(number)",
                created_at: "2020-01-0\(number % 9 + 1)T12:00:00Z",
                updated_at: "2025-12-01T12:00:00Z",
                pushed_at: "2025-12-01T12:00:00Z",
                ssh_url: "git@github.com:stub/\(name).git",
                clone_url: "https://github.com/stub/\(name).git",
                homepage: "https://example.com/\(name)",
                size: 2048 * number,
                stargazers_count: 1000 * number,
                language: "Swift",
                forks_count: 100 * number,
                archived: number % 2 == 0,
                open_issues_count: 10 * number,
                license: license(name: "MIT License"),
                topics: ["stub", keyword],
                visibility: "public",
                default_branch: "main"
            )
        }
    }

    /// A search API response body wrapping `repos`.
    static func searchResultsData(repos: [Repo]) -> Data {
        let items = (try? JSONEncoder().encode(repos)) ?? Data("[]".utf8)
        return Data(#"{"total_count":\#(repos.count),"incomplete_results":false,"items":"#.utf8)
            + items
            + Data("}".utf8)
    }

    /// `Owner` has no memberwise initializer, so build it the way the API does: from JSON.
    private static func owner(login: String, avatarURL: String) -> Owner? {
        let json: [String: Any] = [
            "login": login, "avatar_url": avatarURL, "type": "User", "html_url": "https://github.com/\(login)",
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        return try? JSONDecoder().decode(Owner.self, from: data)
    }

    /// `License` has no memberwise initializer either.
    private static func license(name: String) -> License? {
        let json: [String: Any] = ["key": "mit", "name": name, "spdx_id": "MIT"]
        guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        return try? JSONDecoder().decode(License.self, from: data)
    }

    /// A solid-color square PNG, drawn with Core Graphics so it's safe off the main thread.
    static func avatarPNGData(side: Int = 16) -> Data {
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        guard let image = context.makeImage() else { return Data() }
        return UIImage(cgImage: image).pngData() ?? Data()
    }

    // MARK: - URLProtocol

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let stub = Self.response(for: url)
        if stub.delay > 0 {
            // Runs on URLSession's loader thread, not the main thread.
            Thread.sleep(forTimeInterval: stub.delay)
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: stub.statusCode, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
