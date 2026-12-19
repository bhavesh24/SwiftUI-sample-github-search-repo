//
//  Repo+Display.swift
//  SwiftUISampleApp
//
//  Values the detail screen shows, derived from the raw API fields.
//

import Foundation

extension Repo {
    /// The title for the detail screen.
    var displayName: String {
        name ?? full_name ?? "Repository"
    }

    var htmlURL: URL? { Self.url(from: html_url) }

    /// The project's homepage. GitHub often sends an empty string instead of `null`.
    var homepageURL: URL? { Self.url(from: homepage) }

    var ownerURL: URL? { Self.url(from: owner?.html_url) }

    var createdDate: Date? { Self.date(from: created_at) }
    var updatedDate: Date? { Self.date(from: updated_at) }
    var pushedDate: Date? { Self.date(from: pushed_at) }

    /// Short labels for flags worth calling out, e.g. "Archived" or "Fork".
    var badges: [String] {
        var badges: [String] = []
        if let visibility, !visibility.isEmpty {
            badges.append(visibility.capitalized)
        } else if let isPrivate {
            badges.append(isPrivate ? "Private" : "Public")
        }
        if archived == true { badges.append("Archived") }
        if fork == true { badges.append("Fork") }
        if is_template == true { badges.append("Template") }
        return badges
    }

    /// The repo's size. The API reports it in kilobytes.
    var sizeMeasurement: Measurement<UnitInformationStorage>? {
        size.map { Measurement(value: Double($0), unit: .kilobytes) }
    }

    private static func url(from string: String?) -> URL? {
        guard let string, !string.isEmpty else { return nil }
        return URL(string: string)
    }

    private static func date(from string: String?) -> Date? {
        guard let string else { return nil }
        return try? Date(string, strategy: .iso8601)
    }
}
