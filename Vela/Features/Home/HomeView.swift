import SwiftUI

public struct HomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var appState: AppState
    @Environment(\.velaTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var videos: [VideoItem] = []
    @State private var shorts: [VideoItem] = []
    @State private var selectedCategory: String = "All"
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedChannelID: String?
    @State private var showCacheSheet = false

    private var columns: [GridItem] {
        if sizeClass == .regular {
            return [GridItem(.adaptive(minimum: 310, maximum: 440), spacing: 14)]
        }
        return [GridItem(.flexible(), spacing: 0)]
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Authentic YouTube Horizontal Category Chip Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(InnerTubeClient.homeCategories, id: \.title) { cat in
                            let active = selectedCategory == cat.title
                            Button {
                                guard selectedCategory != cat.title else { return }
                                selectedCategory = cat.title
                                Task { await loadFeed(reset: true) }
                            } label: {
                                Text(cat.title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(active ? theme.chipSelectedText : theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(active ? theme.chipSelectedBg : theme.elevatedSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }

                if isLoading && videos.isEmpty {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(0..<5, id: \.self) { _ in VideoCardSkeleton() }
                    }
                    .padding(.top, 6)
                    .padding(.horizontal, sizeClass == .regular ? 12 : 0)
                } else if let err = errorMessage, videos.isEmpty {
                    EmptyStateCard(
                        icon: "wifi.exclamationmark",
                        title: "Couldn't Load Feed",
                        message: err,
                        buttonTitle: "Retry",
                        action: { Task { await loadFeed(reset: true) } }
                    )
                    .padding(.top, 40)
                } else {
                    let filtered = videos.filter { !settings.shouldFilter(video: $0) }
                    let firstChunk = Array(filtered.prefix(2))
                    let restChunk = Array(filtered.dropFirst(2))

                    LazyVGrid(columns: columns, spacing: sizeClass == .regular ? 20 : 14) {
                        ForEach(firstChunk) { video in
                            VideoCardView(
                                video: video,
                                compact: settings.compactFeedCards && sizeClass == .compact,
                                edgeToEdge: sizeClass == .compact,
                                onSelect: { playback.play(video: video, expand: true) },
                                onChannelTap: { cid, _ in selectedChannelID = cid }
                            )
                        }
                    }
                    .padding(.horizontal, sizeClass == .regular ? 12 : 0)

                    // YouTube-style 2-row Shorts Shelf inside Home
                    if !settings.hideShorts && !settings.hideShortsShelf && !shorts.isEmpty && selectedCategory == "All" {
                        shortsShelf
                            .padding(.vertical, 12)
                    }

                    LazyVGrid(columns: columns, spacing: sizeClass == .regular ? 20 : 14) {
                        ForEach(restChunk) { video in
                            VideoCardView(
                                video: video,
                                compact: settings.compactFeedCards && sizeClass == .compact,
                                edgeToEdge: sizeClass == .compact,
                                onSelect: { playback.play(video: video, expand: true) },
                                onChannelTap: { cid, _ in selectedChannelID = cid }
                            )
                            .onAppear {
                                if video.id == restChunk.last?.id && continuation != nil && !isLoading {
                                    Task { await loadFeed(reset: false) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, sizeClass == .regular ? 12 : 0)

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                    }
                }
            }
            .padding(.bottom, 120)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                BrandWordmark()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    if settings.showCastButton {
                        AirPlayPickerView(tintColor: theme.isDark ? .white : .black)
                            .frame(width: 24, height: 24)
                    }
                    Button { showCacheSheet = true } label: {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                    }
                    Button { appState.isSearchPresented = true } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(theme.textPrimary)
                    }
                }
            }
        }
        .refreshable {
            await loadFeed(reset: true)
        }
        .task {
            if videos.isEmpty { await loadFeed(reset: true) }
        }
        .sheet(isPresented: $showCacheSheet) {
            NavigationStack { CacheManagerView() }
                .environment(\.velaTheme, theme)
        }
        .navigationDestination(isPresented: Binding(
            get: { selectedChannelID != nil },
            set: { if !$0 { selectedChannelID = nil } }
        )) {
            if let cid = selectedChannelID {
                ChannelView(channelId: cid)
            }
        }
    }

    private var shortsShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "play.square.stack.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(theme.accentColor)
                Text("Shorts")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(theme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(shorts.prefix(12)) { short in
                        Button {
                            playback.play(video: short, expand: true)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                CachedAsyncImage(url: short.thumbnailURL)
                                    .frame(width: 148, height: 248)
                                    .clipped()
                                LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(short.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                    if !short.viewCountText.isEmpty {
                                        Text(short.viewCountText)
                                            .font(.caption2)
                                            .foregroundColor(.white.opacity(0.8))
                                    }
                                }
                                .padding(9)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }
        }
    }

    private func loadFeed(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await InnerTubeClient.shared.fetchHomeFeed(
                categoryTitle: selectedCategory,
                continuation: reset ? nil : continuation
            )
            if reset {
                videos = page.videos
                if !page.shorts.isEmpty { shorts = page.shorts }
            } else {
                let existing = Set(videos.map(\.id))
                videos.append(contentsOf: page.videos.filter { !existing.contains($0.id) })
            }
            continuation = page.continuation
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
