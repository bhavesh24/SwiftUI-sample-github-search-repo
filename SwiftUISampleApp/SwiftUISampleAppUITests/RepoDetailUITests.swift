//
//  RepoDetailUITests.swift
//  SwiftUISampleAppUITests
//
//  End-to-end checks of the repo detail screen on iPhone, where the split view collapses to
//  push navigation. The app is launched with `-UITestStubNetwork`, so search results and
//  commit activity come from `UITestStubURLProtocol`. Repos found with the keywords
//  "stats-pending" and "stats-error" get HTTP 202 and HTTP 500 for their commit activity,
//  and "stats-empty" repos get an empty year.
//

import XCTest

final class RepoDetailUITests: XCTestCase {

    /// Must match `UITestStubURLProtocol.launchArgument` (the UI test target can't import the app).
    private static let stubNetworkArgument = "-UITestStubNetwork"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Tapping a result shows its details, its heatmap and, on request, the weekly table.
    @MainActor
    func testOpeningARepoShowsDetailsAndHeatmap() throws {
        let app = launchApp()
        openFirstResult(in: app, searchingFor: "swift")

        XCTAssertTrue(app.navigationBars["swift-1"].waitForExistence(timeout: 10), "detail title missing")
        XCTAssertTrue(app.staticTexts["Stub repository number 1"].exists)
        XCTAssertTrue(element("detail.stars", in: app).exists)
        XCTAssertTrue(element("detail.forks", in: app).exists)

        let heatmap = element("detail.heatmap", in: app)
        scroll(to: heatmap, in: app)
        XCTAssertTrue(element("detail.commitTotal", in: app).exists)

        let tableToggle = app.switches["Show as table"]
        scroll(to: tableToggle, in: app)
        // Tap the switch itself, at the trailing end; the middle of a Toggle is its label.
        tableToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let weekRows = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' commits'"))
        XCTAssertTrue(weekRows.firstMatch.waitForExistence(timeout: 5), "weekly rows didn't appear")
    }

    /// Going back returns to the results list.
    @MainActor
    func testBackReturnsToResults() throws {
        let app = launchApp()
        openFirstResult(in: app, searchingFor: "back")
        XCTAssertTrue(app.navigationBars["back-1"].waitForExistence(timeout: 10))

        app.navigationBars["back-1"].buttons["BackButton"].tap()

        // The search is still active, so the bar shows the search field rather than the
        // "Repos" title. Check that the results are back and the detail screen is gone.
        XCTAssertTrue(app.staticTexts["stub/back-2"].waitForExistence(timeout: 5))
        let detailGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["back-1"]
        )
        XCTAssertEqual(XCTWaiter().wait(for: [detailGone], timeout: 5), .completed, "detail screen still showing")
    }

    /// When GitHub is still computing the statistics after every retry, the screen says so.
    @MainActor
    func testStatisticsStillComputingShowsStillCalculating() throws {
        let app = launchApp()
        openFirstResult(in: app, searchingFor: "stats-pending")

        let message = app.staticTexts["Still calculating"]
        // Three attempts two seconds apart, then the message.
        scroll(to: message, in: app, timeout: 15)
        XCTAssertTrue(app.buttons["Try again"].exists)
    }

    /// A repo without commits in the last year says so instead of drawing an empty heatmap.
    @MainActor
    func testNoCommitsShowsEmptyMessage() throws {
        let app = launchApp()
        openFirstResult(in: app, searchingFor: "stats-empty")

        let message = app.staticTexts["No commits in the last year"]
        scroll(to: message, in: app)
        XCTAssertFalse(element("detail.heatmap", in: app).exists, "an empty year shouldn't draw a heatmap")
        XCTAssertFalse(app.switches["Show as table"].exists)
    }

    /// A failed load shows an error with a retry button.
    @MainActor
    func testActivityErrorOffersRetry() throws {
        let app = launchApp()
        openFirstResult(in: app, searchingFor: "stats-error")

        let message = app.staticTexts["Couldn't load commit activity"]
        scroll(to: message, in: app)
        let retry = app.buttons["Try again"]
        XCTAssertTrue(retry.exists)

        retry.tap()

        XCTAssertTrue(message.waitForExistence(timeout: 10), "the error should come back after retrying")
    }

    // MARK: - Helpers

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append(Self.stubNetworkArgument)
        app.launch()
        return app
    }

    /// Searches for `keyword` and taps the first result.
    @MainActor
    private func openFirstResult(in app: XCUIApplication, searchingFor keyword: String) {
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "search field not found")
        searchField.tap()
        searchField.typeText(keyword + "\n")

        let firstResult = app.staticTexts["stub/\(keyword)-1"]
        XCTAssertTrue(firstResult.waitForExistence(timeout: 10), "no results for \(keyword)")
        firstResult.tap()
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Swipes up until `element` is on screen, waiting up to `timeout` for it to exist.
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication, timeout: TimeInterval = 10) {
        let deadline = Date().addingTimeInterval(timeout)
        while !(element.exists && element.isHittable), Date() < deadline {
            // The element may be further down the list, or still loading.
            app.swipeUp()
            _ = element.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) not found")
    }
}
