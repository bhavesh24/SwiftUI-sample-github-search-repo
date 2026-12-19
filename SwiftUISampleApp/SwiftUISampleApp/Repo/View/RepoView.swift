//
//  ContentView.swift
//  SwiftUISampleApp
//
//  Created by Bhavesh on 18/11/23.
//

import SwiftUI

struct RepoView: View {
    @StateObject var repoViewModel = RepoViewModel()

    var body: some View {
        // Results and detail side by side on wide screens (iPad, the open iPhone Duo);
        // collapses to push navigation on iPhone and the closed iPhone Duo.
        NavigationSplitView {
            ZStack {
                Group {
                    if repoViewModel.error.isEmpty {
                        List(selection: $repoViewModel.selectedRepo) {
                            ForEach(repoViewModel.repos) { item in
                                NavigationLink(value: item) {
                                    RepoRow(item: item)
                                }
                            }
                        }
                        .contentMargins(.top, 0, for: .scrollContent)
                    } else {
                        Text("We are facing some issues")
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 8)
                    }
                }

                if repoViewModel.isLoading {
                    Color.black.opacity(0.1)
                        .ignoresSafeArea()
                    ProgressView()
                        .progressViewStyle(.circular)
                        .controlSize(.large)
                }
            }
            .navigationTitle("Repos")
            .navigationBarTitleDisplayMode(.inline)
        } detail: {
            if let repo = repoViewModel.selectedRepo {
                RepoDetailView(
                    repo: repo,
                    viewModel: RepoDetailViewModel(networkManager: repoViewModel.networkManager)
                )
                // A new identity per repo, so each one starts with fresh detail state.
                .id(repo.id)
            } else {
                ContentUnavailableView(
                    "Select a repository",
                    systemImage: "book.closed",
                    description: Text("Search for repositories, then pick one to see its details.")
                )
            }
        }
        .searchable(text: $repoViewModel.keyword)
        .onSubmit(of: .search) {
            repoViewModel.getRepos(keyword: repoViewModel.keyword)
        }
    }
}

#Preview {
    RepoView(repoViewModel: RepoViewModel())
}

#if DEBUG
/// The split view on wide screens, with sample results and one repo selected.
struct RepoView_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(RepoDetailView_Previews.devices, id: \.self) { device in
            RepoView(repoViewModel: sampleViewModel())
                .previewDevice(PreviewDevice(rawValue: device))
                .previewDisplayName("Search – \(device)")
        }
    }

    @MainActor
    static func sampleViewModel() -> RepoViewModel {
        let viewModel = RepoViewModel(networkManager: .preview)
        viewModel.keyword = "swift"
        viewModel.repos = Repo.sampleList
        viewModel.selectedRepo = .sample
        return viewModel
    }
}
#endif
