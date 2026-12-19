//
//  RepoRow.swift
//  SwiftUISampleApp
//
//  Created by Bhavesh on 18/11/23.
//

import SwiftUI

struct RepoRow: View {
    let item: Repo
    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: item.owner?.avatar_url)
            Text(item.full_name ?? "")
        }
    }
}

#Preview {
    RepoRow(item: Repo(full_name: "SampleRepo"))
}
