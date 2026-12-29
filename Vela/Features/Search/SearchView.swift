import SwiftUI

public struct SearchView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    @State private var query = ""
    @State private var suggestions: [String] = []
    @State private var results = SearchResultsPage()
    @State private var hasSearched = false
    @State private var isLoading = false
    @State private var selectedType: SearchFilterType = .all
    @State private var selectedSort: SearchSortOrder = .relevance
    @State private var selectedDuration: SearchDurationFilter = .any
    @State private var selectedChannelID: String?
    @State private var selectedPlaylistID: String?
    @State private var showFilters = false

    public var body: some View {
        VStack(spacing: 0) {
            // Search Bar
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(theme.textSecondary)
                    TextField("Search videos, channels, or paste URL…", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { performSearch() }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            suggestions = []
                            hasSearched = false
                            results = SearchResultsPage()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(theme.textTertiary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(theme.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    showFilters.toggle()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.semibold))
                        .foregroundColor(theme.accentColor)
                        .frame(width: 40, height: 40)
                        .background(theme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            // Active Content
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !hasSearched && !query.isEmpty && !suggestions.isEmpty {
                        ForEach(suggestions, id: \.self) { sug in
                            Button {
                                query = sug
                                performSearch()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "magnifyingglass").foregroundColor(theme.textTertiary)
                                    Text(sug).foregroundColor(theme.textPrimary)
                                    Spacer()
                                    Image(systemName: "arrow.up.left").font(.caption).foregroundColor(theme.textTertiary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                            }
                            Divider().overlay(theme.subtleBorder).padding(.horizontal, 16)
                        }
                    } else if !hasSearched {
                        // Recent search history
                        if !library.searchHistory.isEmpty {
                            HStack {
                                Text("Recent Searches")
                                    .font(.headline)
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                Button("Clear") { library.clearSearchHistory() }
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(theme.accentColor)
                            }
                            .padding(.horizontal, 14)

                            ForEach(library.searchHistory, id: \.self) { term in
                                HStack {
                                    Button {
                                        query = term
                                        performSearch()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "clock.arrow.circlepath").foregroundColor(theme.textSecondary)
                                            Text(term).foregroundColor(theme.textPrimary)
                                            Spacer()
                                        }
                                    }
                                    Button {
                                        library.removeSearchQuery(term)
                                    } label: {
                                        Image(systemName: "xmark").font(.caption).foregroundColor(theme.textTertiary)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                            }
                        } else {
                            EmptyStateCard(
                                icon: "magnifyingglass",
                                title: "Search Anything",
                                message: "Search YouTube ad-free, or paste any YouTube video / Shorts URL to open it directly in Vela."
                            )
                            .padding(.top, 30)
                        }
                    } else if isLoading && results.videos.isEmpty && results.channels.isEmpty {
                        ForEach(0..<4, id: \.self) { _ in VideoCardSkeleton().padding(.horizontal, 14) }
                    } else {
                        // Channels
                        ForEach(results.channels) { ch in
                            Button {
                                selectedChannelID = ch.id
                            } label: {
                                HStack(spacing: 12) {
                                    CachedAsyncImage(url: ch.avatarURL)
                                        .frame(width: 48, height: 48)
                                        .clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ch.name).font(.subheadline.weight(.bold)).foregroundColor(theme.textPrimary)
                                        Text([ch.handle, ch.subscriberCountText].filter { !$0.isEmpty }.joined(separator: " • "))
                                            .font(.caption).foregroundColor(theme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundColor(theme.textTertiary)
                                }
                                .padding(12)
                                .velaCard(cornerRadius: 12)
                                .padding(.horizontal, 14)
                            }
                            .buttonStyle(.plain)
                        }

                        // Playlists
                        ForEach(results.playlists) { pl in
                            Button {
                                selectedPlaylistID = pl.id
                            } label: {
                                HStack(spacing: 12) {
                                    CachedAsyncImage(url: pl.thumbnailURL)
                                        .frame(width: 110, height: 62)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(pl.title).font(.subheadline.weight(.semibold)).foregroundColor(theme.textPrimary).lineLimit(2)
                                        Text([pl.authorName, pl.videoCountText].filter { !$0.isEmpty }.joined(separator: " • "))
                                            .font(.caption).foregroundColor(theme.textSecondary)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                            }
                            .buttonStyle(.plain)
                        }

                        // Videos
                        let filtered = results.videos.filter { !settings.shouldFilter(video: $0) }
                        ForEach(filtered) { video in
                            VideoCardView(
                                video: video,
                                compact: false,
                                onSelect: { playback.play(video: video, expand: true) },
                                onChannelTap: { cid, _ in selectedChannelID = cid }
                            )
                            .padding(.horizontal, 14)
                        }

                        if results.continuation != nil {
                            Button {
                                Task { await loadMore() }
                            } label: {
                                HStack {
                                    if isLoading { ProgressView().scaleEffect(0.85) }
                                    Text("Load More Results").font(.subheadline.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(theme.elevatedSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }
                .padding(.bottom, 100)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Search")
        .onChange(of: query) { newValue in
            guard !hasSearched else { return }
            Task {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard query == newValue, !newValue.isEmpty else { return }
                suggestions = (try? await InnerTubeClient.shared.searchSuggestions(query: newValue)) ?? []
            }
        }
        .sheet(isPresented: $showFilters) { filtersSheet }
        .navigationDestination(isPresented: Binding(
            get: { selectedChannelID != nil },
            set: { if !$0 { selectedChannelID = nil } }
        )) {
            if let cid = selectedChannelID {
                ChannelView(channelId: cid)
            }
        }
        .navigationDestination(isPresented: Binding(
            get: { selectedPlaylistID != nil },
            set: { if !$0 { selectedPlaylistID = nil } }
        )) {
            if let pid = selectedPlaylistID {
                PlaylistView(playlistId: pid)
            }
        }
    }

    private func performSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Direct YouTube URL / Video ID launcher!
        if let vid = Formatters.extractVideoID(from: trimmed) {
            playback.playVideoID(vid)
            return
        }

        library.addSearchQuery(trimmed)
        hasSearched = true
        suggestions = []
        isLoading = true
        results = SearchResultsPage()
        Task {
            defer { isLoading = false }
            if let res = try? await InnerTubeClient.shared.search(
                query: trimmed,
                type: selectedType,
                sort: selectedSort,
                duration: selectedDuration
            ) {
                results = res
            }
        }
    }

    private func loadMore() async {
        guard let token = results.continuation, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let next = try? await InnerTubeClient.shared.search(query: query, continuation: token) {
            let existing = Set(results.videos.map(\.id))
            results.videos.append(contentsOf: next.videos.filter { !existing.contains($0.id) })
            results.continuation = next.continuation
        }
    }

    private var filtersSheet: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $selectedType) {
                    ForEach(SearchFilterType.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Sort By", selection: $selectedSort) {
                    ForEach(SearchSortOrder.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Duration", selection: $selectedDuration) {
                    ForEach(SearchDurationFilter.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            .navigationTitle("Search Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        showFilters = false
                        if hasSearched { performSearch() }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
