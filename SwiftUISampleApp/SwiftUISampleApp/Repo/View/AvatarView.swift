//
//  AvatarView.swift
//  SwiftUISampleApp
//

import SwiftUI

/// A repo owner's avatar in a circle, with a placeholder until (or unless) it loads.
struct AvatarView: View {
    let urlString: String?
    let size: CGFloat
    @StateObject private var viewModel: AvatarViewModel

    init(urlString: String?, size: CGFloat = 32) {
        self.urlString = urlString
        self.size = size
        // Request @3x pixels, the largest display scale, so the image is sharp everywhere.
        _viewModel = StateObject(wrappedValue: AvatarViewModel(pixelSize: Int((size * 3).rounded())))
    }

    var body: some View {
        Group {
            if let image = viewModel.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityElement()
        .accessibilityLabel("Owner avatar")
        .accessibilityIdentifier(viewModel.image == nil ? "avatar.placeholder" : "avatar.loaded")
        .task(id: urlString) {
            await viewModel.loadImage(from: urlString)
        }
    }
}
