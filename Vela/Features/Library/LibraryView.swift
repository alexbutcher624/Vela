import SwiftUI

public struct LibraryView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var cache: CacheManager
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var appState: AppState
    @Environment(\.velaTheme) private var theme

    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistName = ""
    @State private var showCacheSheet = false
    @State private var showSettingsSheet = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Authentic YouTube "You" Profile Header
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(theme.accentGradient)
                            .frame(width: 58, height: 58)
                        Text("V")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Vela Local Profile")
                            .font(.title3.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        Text("\(library.subscriptions.count) subs • \(library.history.count) watched • No account required")
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)

                // History Horizontal Shelf (matches YouTube "You" tab!)
                if !library.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("History")
                                .font(.headline.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                            Spacer()
                            NavigationLink {
                                HistoryFullView()
                            } label: {
                                Text("View all")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .overlay(Capsule().stroke(theme.subtleBorder, lineWidth: 1))
                            }
                        }
                        .padding(.horizontal, 14)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(library.history.prefix(12)) { entry in
                                    Button {
                                        playback.play(video: entry.video, expand: true)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ZStack(alignment: .bottom) {
                                                CachedAsyncImage(url: entry.video.thumbnailURL)
                                                    .frame(width: 158, height: 89)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                if entry.progressRatio > 0.02 {
                                                    GeometryReader { g in
                                                        ZStack(alignment: .leading) {
                                                            Rectangle().fill(Color.white.opacity(0.28))
                                                            Rectangle().fill(theme.accentColor).frame(width: g.size.width * entry.progressRatio)
                                                        }
                                                    }
                                                    .frame(height: 3)
                                                }
                                            }
                                            Text(entry.video.title)
                                                .font(.caption.weight(.medium))
                                                .foregroundColor(theme.textPrimary)
                                                .lineLimit(2)
                                                .frame(width: 158, alignment: .leading)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                }

                // Playlists Section (including Watch Later & Favorites)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Playlists")
                            .font(.headline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Button {
                            showNewPlaylistAlert = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.body.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                        }
                    }
                    .padding(.horizontal, 14)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            playlistCard(
                                title: "Watch later",
                                subtitle: "\(library.watchLaterPlaylist.videos.count) videos",
                                icon: "clock.fill",
                                thumb: library.watchLaterPlaylist.videos.first?.thumbnailURL,
                                playlist: library.watchLaterPlaylist
                            )
                            playlistCard(
                                title: "Favorites",
                                subtitle: "\(library.favoritesPlaylist.videos.count) videos",
                                icon: "heart.fill",
                                thumb: library.favoritesPlaylist.videos.first?.thumbnailURL,
                                playlist: library.favoritesPlaylist
                            )
                            ForEach(library.playlists.filter { !$0.isSystem }) { pl in
                                playlistCard(
                                    title: pl.name,
                                    subtitle: "\(pl.videos.count) videos",
                                    icon: "music.note.list",
                                    thumb: pl.videos.first?.thumbnailURL,
                                    playlist: pl
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }

                // YouTube-style Action Rows
                VStack(spacing: 0) {
                    NavigationLink { DownloadsView() } label: {
                        menuRow(icon: "arrow.down.to.line.circle", title: "Downloads", trailing: "\(downloads.items.count) items")
                    }
                    Divider().overlay(theme.subtleBorder).padding(.leading, 54)

                    Button { showCacheSheet = true } label: {
                        menuRow(icon: "sparkles", title: "Storage & Clean Cache", trailing: Formatters.byteCount(cache.totalCacheBytes), accent: true)
                    }
                    Divider().overlay(theme.subtleBorder).padding(.leading, 54)

                    NavigationLink { DebugLogView() } label: {
                        menuRow(icon: "terminal", title: "Playback & API Debug Logs", trailing: "\(DebugLogger.shared.entries.count)")
                    }
                    Divider().overlay(theme.subtleBorder).padding(.leading, 54)

                    Button { showSettingsSheet = true } label: {
                        menuRow(icon: "gearshape", title: "Settings", trailing: settings.playbackEngineMode.rawValue)
                    }
                }
                .background(theme.elevatedSurface.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 14)

                // SponsorBlock Lifetime Card
                if settings.sponsorBlockEnabled {
                    HStack(spacing: 12) {
                        Image(systemName: "shield.checkmark.fill")
                            .font(.title2)
                            .foregroundColor(theme.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SponsorBlock Saved You")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                            Text("\(Formatters.duration(settings.sponsorTimeSavedSeconds)) across \(settings.sponsorSkippedCount) skipped segments")
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .velaCard(cornerRadius: 14)
                    .padding(.horizontal, 14)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("You")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    Button { appState.isSearchPresented = true } label: {
                        Image(systemName: "magnifyingglass").foregroundColor(theme.textPrimary)
                    }
                    Button { showSettingsSheet = true } label: {
                        Image(systemName: "gearshape").foregroundColor(theme.textPrimary)
                    }
                }
            }
        }
        .onAppear { cache.refreshStats() }
        .sheet(isPresented: $showCacheSheet) {
            NavigationStack { CacheManagerView() }.environment(\.velaTheme, theme)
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
            .environment(\.velaTheme, theme)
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

    private func playlistCard(title: String, subtitle: String, icon: String, thumb: URL?, playlist: LocalPlaylist) -> some View {
        NavigationLink {
            PlaylistView(playlistId: playlist.id, localPlaylist: playlist)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    if let thumb = thumb {
                        CachedAsyncImage(url: thumb)
                            .frame(width: 150, height: 84)
                            .clipped()
                    } else {
                        Rectangle()
                            .fill(theme.elevatedSurface)
                            .frame(width: 150, height: 84)
                            .overlay(Image(systemName: icon).font(.title3).foregroundColor(theme.textSecondary))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(theme.textSecondary)
            }
            .frame(width: 150, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private func menuRow(icon: String, title: String, trailing: String, accent: Bool = false) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(accent ? theme.accentColor : theme.textPrimary)
                .frame(width: 26)
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(theme.textPrimary)
            Spacer()
            Text(trailing)
                .font(.caption.weight(.semibold))
                .foregroundColor(accent ? theme.accentColor : theme.textSecondary)
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundColor(theme.textTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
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
