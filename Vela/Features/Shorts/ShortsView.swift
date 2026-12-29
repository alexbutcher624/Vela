import SwiftUI
import UIKit

public struct ShortsView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.velaTheme) private var theme

    @State private var shorts: [VideoItem] = []
    @State private var currentIndex: Int = 0
    @State private var isLoading = false

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isLoading && shorts.isEmpty {
                VStack(spacing: 12) {
                    ProgressView().tint(.white).scaleEffect(1.2)
                    Text("Loading Shorts…")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                }
            } else if shorts.isEmpty {
                EmptyStateCard(
                    icon: "bolt.slash",
                    title: "No Shorts Loaded",
                    message: "Pull to refresh or tap below to fetch vertical Shorts.",
                    buttonTitle: "Load Shorts",
                    action: { Task { await load() } }
                )
            } else {
                TabView(selection: $currentIndex) {
                    ForEach(Array(shorts.enumerated()), id: \.element.id) { idx, item in
                        shortCard(item)
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }
        }
        .task {
            if shorts.isEmpty { await load() }
        }
    }

    private func shortCard(_ item: VideoItem) -> some View {
        ZStack(alignment: .bottom) {
            CachedAsyncImage(url: item.highResThumbnailURL ?? item.thumbnailURL, contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.25), .clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )

            // Play trigger in center
            Button {
                playback.play(video: item, expand: true)
            } label: {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 72, height: 72)
                    Image(systemName: "play.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)
                        .offset(x: 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom overlay metadata & actions
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if !item.channelName.isEmpty {
                        Text(item.channelName)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                    }
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(3)
                    if !item.viewCountText.isEmpty {
                        Text(item.viewCountText)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.78))
                    }
                }

                Spacer()

                VStack(spacing: 18) {
                    Button {
                        library.toggleVideo(item, inPlaylist: LocalPlaylist.watchLaterID)
                        playback.showToast("Saved to Watch Later")
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "bookmark.fill")
                                .font(.title2)
                            Text("Save").font(.caption2)
                        }
                        .foregroundColor(.white)
                    }
                    Button {
                        UIPasteboard.general.string = "https://youtube.com/shorts/\(item.id)"
                        playback.showToast("Copied Short link")
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.title2)
                            Text("Share").font(.caption2)
                        }
                        .foregroundColor(.white)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 92)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        if let fetched = try? await InnerTubeClient.shared.fetchShortsFeed() {
            shorts = fetched
        }
    }
}
