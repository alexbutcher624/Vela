import SwiftUI

public struct HomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var cache: CacheManager
    @Environment(\.velaTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var videos: [VideoItem] = []
    @State private var shorts: [VideoItem] = []
    @State private var chips: [FeedChip] = []
    @State private var selectedChip: String = "All"
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedChannelID: String?
    @State private var showCacheSheet = false
    @State private var showSettingsSheet = false

    private var columns: [GridItem] {
        if sizeClass == .regular {
            return [GridItem(.adaptive(minimum: 290, maximum: 420), spacing: 18)]
        }
        return [GridItem(.flexible())]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Feed category chips
                if !chips.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(chips) { chip in
                                Button {
                                    selectedChip = chip.title
                                    Task { await loadFeed(reset: true, chipToken: chip.continuationToken) }
                                } label: {
                                    Text(chip.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(selectedChip == chip.title ? .white : theme.textPrimary)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(selectedChip == chip.title ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.elevatedSurface))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }

                // Shorts Carousel (if enabled & available)
                if !settings.hideShorts && !shorts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Shorts", systemImage: "bolt.fill")
                            .font(.headline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 14)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(shorts.prefix(12)) { short in
                                    Button {
                                        playback.play(video: short, expand: true)
                                    } label: {
                                        ZStack(alignment: .bottomLeading) {
                                            CachedAsyncImage(url: short.thumbnailURL)
                                                .frame(width: 132, height: 224)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            Text(short.title)
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(2)
                                                .padding(9)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }

                // Main Feed Grid
                if isLoading && videos.isEmpty {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(0..<6, id: \.self) { _ in VideoCardSkeleton() }
                    }
                    .padding(.horizontal, 14)
                } else if let err = errorMessage, videos.isEmpty {
                    EmptyStateCard(
                        icon: "wifi.exclamationmark",
                        title: "Couldn't Load Feed",
                        message: err,
                        buttonTitle: "Try Again",
                        action: { Task { await loadFeed(reset: true) } }
                    )
                } else {
                    let filtered = videos.filter { !settings.shouldFilter(video: $0) }
                    LazyVGrid(columns: columns, spacing: 22) {
                        ForEach(filtered) { video in
                            VideoCardView(
                                video: video,
                                compact: settings.compactFeedCards && sizeClass == .compact,
                                onSelect: { playback.play(video: video, expand: true) },
                                onChannelTap: { cid, _ in selectedChannelID = cid }
                            )
                            .onAppear {
                                if video.id == filtered.last?.id && continuation != nil && !isLoading {
                                    Task { await loadFeed(reset: false) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                BrandWordmark()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    Button { showCacheSheet = true } label: {
                        Image(systemName: "sparkles.rectangle.stack")
                            .foregroundColor(theme.textSecondary)
                    }
                    if sizeClass == .compact {
                        Button { showSettingsSheet = true } label: {
                            Image(systemName: "gearshape.fill")
                                .foregroundColor(theme.textPrimary)
                        }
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
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSettingsSheet = false }
                        }
                    }
            }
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

    private func loadFeed(reset: Bool, chipToken: String? = nil) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await InnerTubeClient.shared.fetchHomeFeed(
                continuation: chipToken ?? (reset ? nil : continuation)
            )
            if reset {
                videos = page.videos
                shorts = page.shorts
                if !page.chips.isEmpty { chips = page.chips }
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
