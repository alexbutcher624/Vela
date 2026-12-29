import SwiftUI

public struct LibraryView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var cache: CacheManager
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.velaTheme) private var theme

    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistName = ""
    @State private var showCacheSheet = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Quick Clean Cache Banner
                Button {
                    showCacheSheet = true
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(theme.accentGradient)
                                .frame(width: 44, height: 44)
                            Image(systemName: "sparkles")
                                .font(.body.weight(.bold))
                                .foregroundColor(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Storage & Clean Cache")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                            Text("\(Formatters.byteCount(cache.totalCacheBytes)) cache • \(Formatters.byteCount(cache.offlineDownloadsBytes)) downloads")
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                        Text("Clean")
                            .font(.caption.weight(.bold))
                            .foregroundColor(theme.accentColor)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(theme.accentColor.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    .padding(14)
                    .velaCard(cornerRadius: 16)
                }
                .buttonStyle(.plain)

                // Quick Navigation Tiles
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    NavigationLink {
                        DownloadsView()
                    } label: {
                        libraryTile(icon: "arrow.down.circle.fill", title: "Downloads", count: "\(downloads.items.count)", tint: theme.accentColor)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        PlaylistView(playlistId: LocalPlaylist.watchLaterID, localPlaylist: library.watchLaterPlaylist)
                    } label: {
                        libraryTile(icon: "clock.fill", title: "Watch Later", count: "\(library.watchLaterPlaylist.videos.count)", tint: .blue)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        PlaylistView(playlistId: LocalPlaylist.favoritesID, localPlaylist: library.favoritesPlaylist)
                    } label: {
                        libraryTile(icon: "heart.fill", title: "Favorites", count: "\(library.favoritesPlaylist.videos.count)", tint: .pink)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        HistoryFullView()
                    } label: {
                        libraryTile(icon: "clock.arrow.circlepath", title: "History", count: "\(library.history.count)", tint: .purple)
                    }
                    .buttonStyle(.plain)
                }

                // Recent History Strip
                if !library.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Continue Watching")
                            .font(.headline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(library.history.prefix(12)) { entry in
                                    Button {
                                        playback.play(video: entry.video, expand: true)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ZStack(alignment: .bottom) {
                                                CachedAsyncImage(url: entry.video.thumbnailURL)
                                                    .frame(width: 170, height: 96)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                if entry.progressRatio > 0.02 {
                                                    GeometryReader { g in
                                                        ZStack(alignment: .leading) {
                                                            Rectangle().fill(Color.white.opacity(0.25))
                                                            Rectangle().fill(theme.accentColor).frame(width: g.size.width * entry.progressRatio)
                                                        }
                                                    }
                                                    .frame(height: 3)
                                                }
                                            }
                                            Text(entry.video.title)
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(theme.textPrimary)
                                                .lineLimit(2)
                                                .frame(width: 170, alignment: .leading)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // Local Custom Playlists
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Playlists")
                            .font(.headline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Button {
                            showNewPlaylistAlert = true
                        } label: {
                            Label("New", systemImage: "plus")
                                .font(.caption.weight(.bold))
                                .foregroundColor(theme.accentColor)
                        }
                    }

                    ForEach(library.playlists.filter { !$0.isSystem }) { pl in
                        NavigationLink {
                            PlaylistView(playlistId: pl.id, localPlaylist: pl)
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(theme.elevatedSurface)
                                    .frame(width: 60, height: 42)
                                    .overlay(Image(systemName: "music.note.list").foregroundColor(theme.accentColor))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pl.name).font(.subheadline.weight(.semibold)).foregroundColor(theme.textPrimary)
                                    Text("\(pl.videos.count) videos").font(.caption).foregroundColor(theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundColor(theme.textTertiary)
                            }
                            .padding(12)
                            .velaCard(cornerRadius: 12)
                        }
                        .buttonStyle(.plain)
                    }
                    if library.playlists.filter({ !$0.isSystem }).isEmpty {
                        Text("Create local playlists to organize your videos without a Google account.")
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                            .padding(.vertical, 4)
                    }
                }

                // SponsorBlock Lifetime Savings Card
                if settings.sponsorBlockEnabled {
                    HStack(spacing: 12) {
                        Image(systemName: "shield.checkmark.fill")
                            .font(.title2)
                            .foregroundColor(theme.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SponsorBlock Stats")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                            Text("Skipped \(settings.sponsorSkippedCount) segments • Saved \(Formatters.duration(settings.sponsorTimeSavedSeconds))")
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .velaCard(cornerRadius: 14)
                }
            }
            .padding(14)
            .padding(.bottom, 100)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Library")
        .onAppear { cache.refreshStats() }
        .sheet(isPresented: $showCacheSheet) {
            NavigationStack { CacheManagerView() }
        }
        .alert("New Playlist", isPresented: $showNewPlaylistAlert) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Create") {
                library.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
            Button("Cancel", role: .cancel) { newPlaylistName = "" }
        }
    }

    private func libraryTile(icon: String, title: String, count: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(tint)
                Spacer()
                Text(count)
                    .font(.caption.weight(.bold))
                    .foregroundColor(theme.textSecondary)
            }
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(theme.textPrimary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .velaCard(cornerRadius: 14)
    }
}

public struct HistoryFullView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager

    public var body: some View {
        List {
            if library.history.isEmpty {
                EmptyStateCard(
                    icon: "clock",
                    title: "No Watch History",
                    message: "Videos you watch are saved locally on this device so you can resume where you left off."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(library.history) { entry in
                    VideoCardView(
                        video: entry.video,
                        compact: true,
                        onSelect: { playback.play(video: entry.video, expand: true) }
                    )
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            library.removeHistoryItem(videoId: entry.video.id)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !library.history.isEmpty {
                    Button("Clear", role: .destructive) { library.clearHistory() }
                }
            }
        }
    }
}
