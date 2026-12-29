import SwiftUI
import UIKit

public struct CachedAsyncImage: View {
    public let url: URL?
    public var contentMode: ContentMode = .fill

    @State private var uiImage: UIImage?
    @State private var loadedURL: URL?

    public init(url: URL?, contentMode: ContentMode = .fill) {
        self.url = url
        self.contentMode = contentMode
    }

    public var body: some View {
        Group {
            if let img = uiImage {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.14))
                    .overlay(
                        Image(systemName: "play.rectangle.fill")
                            .foregroundColor(.gray.opacity(0.25))
                            .font(.title3)
                    )
            }
        }
        .task(id: url) {
            guard let url = url else {
                uiImage = nil
                return
            }
            if loadedURL == url && uiImage != nil { return }
            if let cached = ImageCache.shared.image(for: url) {
                self.uiImage = cached
                self.loadedURL = url
                return
            }
            if let fetched = await ImageCache.shared.loadImage(from: url) {
                self.uiImage = fetched
                self.loadedURL = url
            }
        }
    }
}
