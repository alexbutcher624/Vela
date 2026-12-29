import SwiftUI

public struct PlaylistView: View {
    public let playlistId: String
    public var localPlaylist: LocalPlaylist? = nil

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    @State private var remoteDetail: PlaylistDetail?
    @State private var isLoading = false

    private var videos: [VideoItem] {
        if let local = localPlaylist {
            return library.playlists.first(where: { $0.id == local.id })?.videos ?? local.videos
        }
        return remoteDetail?.videos ?? []
    }

    private var title: String {
        localPlaylist?.name ?? remoteDetail?.title ?? "Playlist"
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if isLoading && videos.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                } else {
                    HStack(spacing: 12) {
                        Button {
                            playback.playAll(videos, startIndex: 0)
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(theme.accentGradient)
                                .clipShape(Capsule())
                        }
                        .disabled(videos.isEmpty)

                        Button {
                            playback.playAll(videos.shuffled(), startIndex: 0)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(theme.elevatedSurface)
                                .clipShape(Capsule())
                        }
                        .disabled(videos.isEmpty)
                    }
                    .padding(.horizontal, 14)

                    if videos.isEmpty {
                        EmptyStateCard(
                            icon: "music.note.list",
                            title: "Empty Playlist",
                            message: "Save videos here from any card menu or the watch screen."
                        )
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(Array(videos.enumerated()), id: \.element.id) { idx, video in
                                VideoCardView(
                                    video: video,
                                    compact: true,
                                    onSelect: { playback.playAll(videos, startIndex: idx) }
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 100)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if localPlaylist == nil {
                isLoading = true
                remoteDetail = try? await InnerTubeClient.shared.fetchPlaylist(playlistId: playlistId)
                isLoading = false
            }
        }
    }
}
