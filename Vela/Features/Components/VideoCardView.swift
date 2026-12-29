import SwiftUI
import UIKit

public struct VideoCardView: View {
    public let video: VideoItem
    public var compact: Bool = false
    public var onSelect: () -> Void
    public var onChannelTap: ((String, String) -> Void)? = nil

    @Environment(\.velaTheme) private var theme
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager

    @State private var displayTitle: String?
    @State private var displayThumbnail: URL?

    public init(
        video: VideoItem,
        compact: Bool = false,
        onSelect: @escaping () -> Void,
        onChannelTap: ((String, String) -> Void)? = nil
    ) {
        self.video = video
        self.compact = compact
        self.onSelect = onSelect
        self.onChannelTap = onChannelTap
    }

    private var progress: Double {
        library.progressRatio(for: video.id)
    }

    public var body: some View {
        Button(action: onSelect) {
            if compact {
                compactLayout
            } else {
                standardLayout
            }
        }
        .buttonStyle(.plain)
        .contextMenu { contextMenuItems }
        .task(id: video.id) {
            guard settings.deArrowEnabled else { return }
            if let branding = await DeArrowService.shared.fetchBranding(for: video.id) {
                if let t = branding.title { displayTitle = t }
                if settings.deArrowReplaceThumbnails, let ts = branding.thumbnailTimestamp {
                    displayThumbnail = DeArrowService.shared.thumbnailURL(for: video.id, timestamp: ts)
                }
            }
        }
    }

    private var standardLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            thumbnailView
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(alignment: .top, spacing: 10) {
                if settings.showChannelAvatars {
                    Button {
                        if !video.channelId.isEmpty {
                            onChannelTap?(video.channelId, video.channelName)
                        }
                    } label: {
                        CachedAsyncImage(url: video.channelAvatarURL)
                            .frame(width: 36, height: 36)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayTitle ?? video.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 4) {
                        Text(metaLine)
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 2)
        }
    }

    private var compactLayout: some View {
        HStack(alignment: .top, spacing: 12) {
            thumbnailView
                .frame(width: 154, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(displayTitle ?? video.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !video.channelName.isEmpty {
                    Text(video.channelName)
                        .font(.caption.weight(.medium))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }

                let stats = [video.viewCountText, video.publishedText].filter { !$0.isEmpty }.joined(separator: " • ")
                if !stats.isEmpty {
                    Text(stats)
                        .font(.caption2)
                        .foregroundColor(theme.textTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var thumbnailView: some View {
        ZStack(alignment: .bottomTrailing) {
            CachedAsyncImage(url: displayThumbnail ?? video.thumbnailURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            if settings.showThumbnailDuration && !video.durationText.isEmpty {
                Text(video.durationText)
                    .font(.caption2.weight(.bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(video.isLive ? Color.red.opacity(0.92) : Color.black.opacity(0.78))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .padding(7)
            }

            if progress > 0.02 {
                VStack {
                    Spacer()
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.25))
                            Rectangle()
                                .fill(theme.accentColor)
                                .frame(width: geo.size.width * min(progress, 1))
                        }
                    }
                    .frame(height: 3)
                }
            }
        }
    }

    private var metaLine: String {
        [video.channelName, video.viewCountText, video.publishedText]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button {
            playback.addToQueue(video, playNext: true)
        } label: {
            Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button {
            playback.addToQueue(video, playNext: false)
        } label: {
            Label("Add to Queue", systemImage: "text.append")
        }
        Button {
            library.toggleVideo(video, inPlaylist: LocalPlaylist.watchLaterID)
            playback.showToast(library.isInPlaylist(LocalPlaylist.watchLaterID, videoId: video.id) ? "Saved to Watch Later" : "Removed from Watch Later")
        } label: {
            Label(
                library.isInPlaylist(LocalPlaylist.watchLaterID, videoId: video.id) ? "Remove Watch Later" : "Save to Watch Later",
                systemImage: "clock.fill"
            )
        }
        Button {
            library.toggleVideo(video, inPlaylist: LocalPlaylist.favoritesID)
            playback.showToast(library.isInPlaylist(LocalPlaylist.favoritesID, videoId: video.id) ? "Added to Favorites" : "Removed from Favorites")
        } label: {
            Label(
                library.isInPlaylist(LocalPlaylist.favoritesID, videoId: video.id) ? "Unfavorite" : "Favorite",
                systemImage: "heart.fill"
            )
        }
        if !video.channelId.isEmpty {
            Button {
                onChannelTap?(video.channelId, video.channelName)
            } label: {
                Label("Open Channel", systemImage: "person.crop.circle")
            }
            Button(role: .destructive) {
                if !settings.blockedChannelIds.contains(video.channelId) {
                    settings.blockedChannelIds.append(video.channelId)
                    playback.showToast("Hidden \(video.channelName)")
                }
            } label: {
                Label("Hide Channel", systemImage: "eye.slash")
            }
        }
        Button {
            let link = "https://youtu.be/\(video.id)"
            UIPasteboard.general.string = link
            playback.showToast("Copied clean link")
        } label: {
            Label("Copy Clean Link", systemImage: "link")
        }
    }
}
