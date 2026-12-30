import SwiftUI
import UIKit
import WebKit

/// Live inline-playing vertical YouTube Short surface (auto-plays as you swipe!).
private struct ShortInlineWebView: UIViewRepresentable {
    let videoId: String
    let isActive: Bool

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.backgroundColor = .black
        wv.isOpaque = false
        wv.scrollView.isScrollEnabled = false
        wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"
        if isActive { load(wv) }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if isActive && uiView.url == nil {
            load(uiView)
        } else if !isActive {
            uiView.evaluateJavaScript("try{var v=document.querySelector('video');if(v)v.pause();}catch(e){}", completionHandler: nil)
        }
    }

    private func load(_ wv: WKWebView) {
        let html = """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
        <style>*{margin:0;padding:0}html,body,iframe{width:100%;height:100%;background:#000;border:0;overflow:hidden}</style>
        </head><body>
        <iframe src="https://www.youtube-nocookie.com/embed/\(videoId)?autoplay=1&playsinline=1&loop=1&playlist=\(videoId)&controls=0&rel=0&modestbranding=1&iv_load_policy=3"
          allow="autoplay; encrypted-media; picture-in-picture" allowfullscreen></iframe>
        </body></html>
        """
        wv.loadHTMLString(html, baseURL: URL(string: "https://www.youtube-nocookie.com"))
    }
}

public struct ShortsView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var settings: AppSettings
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
                    icon: "play.square.stack",
                    title: "Couldn't Load Shorts",
                    message: "Tap below to fetch vertical Shorts.",
                    buttonTitle: "Load Shorts",
                    action: { Task { await load() } }
                )
            } else {
                TabView(selection: $currentIndex) {
                    ForEach(Array(shorts.enumerated()), id: \.element.id) { idx, item in
                        shortPage(item, isActive: idx == currentIndex)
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

    private func shortPage(_ item: VideoItem, isActive: Bool) -> some View {
        ZStack(alignment: .bottom) {
            // Live auto-playing Short (falls back to poster while inactive so scrolling is silky fast)
            if isActive {
                ShortInlineWebView(videoId: item.id, isActive: true)
                    .ignoresSafeArea()
            } else {
                CachedAsyncImage(url: item.highResThumbnailURL ?? item.thumbnailURL, contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }

            // Bottom gradient for readability
            LinearGradient(
                colors: [.clear, .clear, .black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            // Authentic YouTube Shorts Overlay
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if !item.channelName.isEmpty {
                        HStack(spacing: 6) {
                            Text(item.channelName)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                            let isSub = library.isSubscribed(channelId: item.channelId)
                            if !item.channelId.isEmpty {
                                Button {
                                    library.toggleSubscription(channelId: item.channelId, name: item.channelName)
                                    playback.showToast(isSub ? "Unsubscribed" : "Subscribed")
                                } label: {
                                    Text(isSub ? "Subscribed" : "Subscribe")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(isSub ? .white : .black)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(isSub ? Color.white.opacity(0.25) : Color.white)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }
                    Text(item.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                }

                Spacer()

                // Right-hand YouTube Shorts Action Column
                VStack(spacing: 18) {
                    Button {
                        library.toggleVideo(item, inPlaylist: LocalPlaylist.favoritesID)
                        playback.showToast("Saved to Favorites")
                    } label: {
                        shortAction(icon: library.isInPlaylist(LocalPlaylist.favoritesID, videoId: item.id) ? "heart.fill" : "heart", label: "Like", tint: library.isInPlaylist(LocalPlaylist.favoritesID, videoId: item.id) ? theme.accentColor : .white)
                    }

                    Button {
                        library.toggleVideo(item, inPlaylist: LocalPlaylist.watchLaterID)
                        playback.showToast("Saved to Watch later")
                    } label: {
                        shortAction(icon: "bookmark.fill", label: "Save")
                    }

                    Button {
                        playback.play(video: item, expand: true)
                    } label: {
                        shortAction(icon: "arrow.up.left.and.arrow.down.right", label: "Full")
                    }

                    if let url = URL(string: "https://youtube.com/shorts/\(item.id)") {
                        ShareLink(item: url) {
                            shortAction(icon: "arrowshape.turn.up.right.fill", label: "Share")
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 76)

            // YTShortsProgress accent bar at bottom
            if settings.showShortsProgressBar {
                Rectangle()
                    .fill(theme.accentColor.opacity(0.9))
                    .frame(height: 2.5)
                    .padding(.bottom, 50)
            }
        }
    }

    private func shortAction(icon: String, label: String, tint: Color = .white) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(tint)
                .shadow(color: .black.opacity(0.6), radius: 4)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 3)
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
