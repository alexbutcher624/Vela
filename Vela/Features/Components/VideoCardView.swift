import SwiftUI
import UIKit

public struct VideoCardView: View {
    public let video: VideoItem
    public var compact: Bool = false
    public var edgeToEdge: Bool = true
    public var onSelect: () -> Void
    public var onChannelTap: ((String, String) -> Void)? = nil

    @Environment(\.velaTheme) private var theme
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager

    @State private var displayTitle: String?
    @State private var displayThumbnail: URL?
    @State private var showMoreSheet = false

    public init(
        video: VideoItem,
        compact: Bool = false,
        edgeToEdge: Bool = true,
        onSelect: @escaping () -> Void,
        onChannelTap: ((String, String) -> Void)? = nil
    ) {
        self.video = video
        self.compact = compact
        self.edgeToEdge = edgeToEdge
        self.onSelect = onSelect
        self.onChannelTap = onChannelTap
    }

    private var progress: Double { library.progressRatio(for: video.id) }

    public var body: some View {
        Button(action: onSelect) {
            if compact { compactLayout } else { youtubeFeedLayout }
        }
        .buttonStyle(.plain)
        .contextMenu { contextMenuItems }
        .confirmationDialog(displayTitle ?? video.title, isPresented: $showMoreSheet, titleVisibility: .visible) {
            contextMenuItems
        }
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

    private var youtubeFeedLayout: some View {
        VStack(alignment: .leading, spacing: 11) {
            thumbnailView
                .aspectRatio(16 / 9, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: edgeToEdge ? 0 : 12, style: .continuous))

            HStack(alignment: .top, spacing: 11) {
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

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayTitle ?? video.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(metaLine)
                        .font(.system(size: 12.5))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 2)

                Button {
                    showMoreSheet = true
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(theme.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, edgeToEdge ? 12 : 2)
        }
        .padding(.bottom, 6)
    }

    private var compactLayout: some View {
        HStack(alignment: .top, spacing: 10) {
            thumbnailView
                .frame(width: 158, height: 89)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(displayTitle ?? video.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !video.channelName.isEmpty {
                    Text(video.channelName)
                        .font(.system(size: 12))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }

                let stats = [video.viewCountText, video.publishedText].filter { !$0.isEmpty }.joined(separator: " • ")
                if !stats.isEmpty {
                    Text(stats)
                        .font(.system(size: 11.5))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { showMoreSheet = true } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
        }
    }

    private var thumbnailView: some View {
        ZStack(alignment: .bottomTrailing) {
            CachedAsyncImage(url: displayThumbnail ?? video.thumbnailURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            if settings.showThumbnailDuration && !video.durationText.isEmpty {
                Text(video.durationText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(video.isLive ? Color(red: 0.90, green: 0.0, blue: 0.1) : Color.black.opacity(0.82))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(7)
            }

            if progress > 0.02 {
                VStack {
                    Spacer()
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Color.white.opacity(0.28))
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
        Button { playback.addToQueue(video, playNext: true) } label: {
            Label("Play next in queue", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button { playback.addToQueue(video, playNext: false) } label: {
            Label("Add to queue", systemImage: "text.append")
        }
        Button {
            library.toggleVideo(video, inPlaylist: LocalPlaylist.watchLaterID)
            playback.showToast(library.isInPlaylist(LocalPlaylist.watchLaterID, videoId: video.id) ? "Saved to Watch later" : "Removed from Watch later")
        } label: {
            Label(library.isInPlaylist(LocalPlaylist.watchLaterID, videoId: video.id) ? "Remove from Watch later" : "Save to Watch later", systemImage: "clock")
        }
        Button {
            library.toggleVideo(video, inPlaylist: LocalPlaylist.favoritesID)
            playback.showToast(library.isInPlaylist(LocalPlaylist.favoritesID, videoId: video.id) ? "Added to Favorites" : "Removed from Favorites")
        } label: {
            Label(library.isInPlaylist(LocalPlaylist.favoritesID, videoId: video.id) ? "Remove Favorite" : "Add to Favorites", systemImage: "heart")
        }
        if !video.channelId.isEmpty {
            Button { onChannelTap?(video.channelId, video.channelName) } label: {
                Label("Go to channel", systemImage: "person.crop.circle")
            }
            Button(role: .destructive) {
                if !settings.blockedChannelIds.contains(video.channelId) {
                    settings.blockedChannelIds.append(video.channelId)
                    playback.showToast("Channel hidden")
                }
            } label: {
                Label("Don't recommend channel", systemImage: "eye.slash")
            }
        }
        Button {
            UIPasteboard.general.string = "https://youtu.be/\(video.id)"
            playback.showToast("Link copied")
        } label: {
            Label("Share / Copy link", systemImage: "square.and.arrow.up")
        }
    }
}
