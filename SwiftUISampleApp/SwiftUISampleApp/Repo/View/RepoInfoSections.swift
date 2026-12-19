//
//  RepoInfoSections.swift
//  SwiftUISampleApp
//
//  The detail screen's information about a repo, as List sections. Everything comes from
//  the search result, so nothing here loads data. Rows for missing values are hidden.
//

import SwiftUI

struct RepoInfoSections: View {
    let repo: Repo

    var body: some View {
        Section {
            header
            if !repo.badges.isEmpty {
                badges
            }
            stats
        }

        if repo.language != nil || repo.license?.name != nil || repo.default_branch != nil || !(repo.topics ?? []).isEmpty {
            Section("About") {
                if let language = repo.language {
                    LabeledContent("Language", value: language)
                }
                if let license = repo.license?.name {
                    LabeledContent("License", value: license)
                }
                if let branch = repo.default_branch {
                    LabeledContent("Default branch", value: branch)
                }
                if let topics = repo.topics, !topics.isEmpty {
                    topicList(topics)
                }
            }
        }

        if repo.createdDate != nil || repo.updatedDate != nil || repo.pushedDate != nil {
            Section("Dates") {
                dateRow("Last push", repo.pushedDate)
                dateRow("Updated", repo.updatedDate)
                dateRow("Created", repo.createdDate)
            }
        }

        if repo.htmlURL != nil || repo.homepageURL != nil || repo.ownerURL != nil || repo.clone_url != nil || repo.ssh_url != nil {
            Section("Links") {
                if let url = repo.htmlURL {
                    Link(destination: url) { Label("Open on GitHub", systemImage: "safari") }
                }
                if let url = repo.homepageURL {
                    Link(destination: url) { Label("Homepage", systemImage: "house") }
                }
                if let url = repo.ownerURL, let login = repo.owner?.login {
                    Link(destination: url) { Label("Owner: \(login)", systemImage: "person") }
                }
                if let clone = repo.clone_url {
                    copyableRow("HTTPS clone URL", clone)
                }
                if let ssh = repo.ssh_url {
                    copyableRow("SSH clone URL", ssh)
                }
            }
        }
    }

    // MARK: - Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                AvatarView(urlString: repo.owner?.avatar_url, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(repo.full_name ?? repo.displayName)
                        .font(.headline)
                    if let login = repo.owner?.login {
                        Text([login, repo.owner?.type].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let description = repo.description, !description.isEmpty {
                Text(description)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("detail.header")
    }

    private var badges: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(repo.badges, id: \.self) { badge in
                    Text(badge)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Two columns, so the grid divides evenly when an iPhone Duo is folded.
    private var stats: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow {
                stat("Stars", systemImage: "star", value: repo.stargazers_count, id: "detail.stars")
                stat("Forks", systemImage: "tuningfork", value: repo.forks_count, id: "detail.forks")
            }
            GridRow {
                stat("Open issues & PRs", systemImage: "exclamationmark.circle", value: repo.open_issues_count, id: "detail.issues")
                VStack(alignment: .leading, spacing: 2) {
                    Label("Size", systemImage: "internaldrive")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let size = repo.sizeMeasurement {
                        Text(size, format: .byteCount(style: .file))
                            .font(.title3.monospacedDigit())
                    } else {
                        Text("—").font(.title3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }

    private func stat(_ title: String, systemImage: String, value: Int?, id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Group {
                if let value {
                    Text(value, format: .number.notation(.compactName))
                } else {
                    Text("—")
                }
            }
            .font(.title3.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func topicList(_ topics: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Topics")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(topics, id: \.self) { topic in
                        Text(topic)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func dateRow(_ title: String, _ date: Date?) -> some View {
        if let date {
            LabeledContent(title) {
                Text(date, format: .relative(presentation: .named))
            }
        }
    }

    private func copyableRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
    }
}

#if DEBUG
#Preview {
    List {
        RepoInfoSections(repo: .sample)
    }
}
#endif
