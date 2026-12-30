import SwiftUI
import UIKit

public struct WatchView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.velaTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showDescriptionSheet = false
    @State private var showDownloadSheet = false
    @State private var showQueueSheet = false
    @State private var showAISummary = false
    @State private var showPlaylistPicker = false
    @State private var showCommentsSheet = false
    @State private var navigateChannelID: String?

    public var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()

            if playback.isFullscreen {
                VideoPlayerView(
                    onDismiss: { playback.isFullscreen = false },
                    onToggleFullscreen: { playback.isFullscreen = false }
                )
                .ignoresSafeArea()
            } else if sizeClass == .regular {
                iPadWatchLayout
            } else {
                iPhoneWatchLayout
            }
        }
        .sheet(isPresented: $showDescriptionSheet) { descriptionSheet }
        .sheet(isPresented: $showDownloadSheet) {
            if let d = playback.currentDetail { DownloadSheetView(detail: d) }
        }
        .sheet(isPresented: $showQueueSheet) { QueueSheetView() }
        .sheet(isPresented: $showAISummary) {
            if let d = playback.currentDetail { AISummarySheetView(detail: d) }
        }
        .sheet(isPresented: $showPlaylistPicker) { playlistPickerSheet }
        .sheet(isPresented: $showCommentsSheet) { commentsModalSheet }
        .sheet(item: Binding(
            get: { navigateChannelID.map { IdentifiedChannelID(id: $0) } },
            set: { navigateChannelID = $0?.id }
        )) { wrapper in
            NavigationStack {
                ChannelView(channelId: wrapper.id)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { navigateChannelID = nil }
                        }
                    }
            }
            .environment(\.velaTheme, theme)
        }
    }

    private var iPhoneWatchLayout: some View {
        VStack(spacing: 0) {
            VideoPlayerView(
                onDismiss: { playback.isWatchPresented = false },
                onToggleFullscreen: { playback.isFullscreen = true }
            )
            .aspectRatio(16 / 9, contentMode: .fit)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    headerMetadata
                        .padding(.horizontal, 12)
                    channelRow
                        .padding(.horizontal, 12)
                    youtubeActionPills
                    if let chapters = playback.currentDetail?.chapters, !chapters.isEmpty {
                        chaptersStrip(chapters)
                    }
                    if !settings.hideComments {
                        commentsPreviewCard
                            .padding(.horizontal, 12)
                    }
                    if !settings.hideRelatedVideos {
                        relatedFeed(edgeToEdge: true, compact: false)
                            .padding(.top, 6)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 36)
            }
        }
    }

    private var iPadWatchLayout: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 0) {
                VideoPlayerView(
                    onDismiss: { playback.isWatchPresented = false },
                    onToggleFullscreen: { playback.isFullscreen = true }
                )
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        headerMetadata
                        channelRow
                        youtubeActionPills
                        if let chapters = playback.currentDetail?.chapters, !chapters.isEmpty {
                            chaptersStrip(chapters)
                        }
                        if !settings.hideComments { commentsPreviewCard }
                    }
                    .padding(.vertical, 12)
                }
            }
            .frame(maxWidth: .infinity)

            if !settings.hideRelatedVideos {
                ScrollView {
                    relatedFeed(edgeToEdge: false, compact: true)
                        .padding(.top, 12)
                        .padding(.bottom, 32)
                }
                .frame(width: 350)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - YouTube-Authentic Watch Sections

    private var headerMetadata: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(playback.currentDetail?.title ?? playback.currentVideo?.title ?? "")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                showDescriptionSheet = true
            } label: {
                HStack(spacing: 5) {
                    if let views = playback.currentDetail?.viewCountText, !views.isEmpty {
                        Text(views)
                    }
                    if let date = playback.currentDetail?.publishedDateText, !date.isEmpty {
                        Text(date)
                    }
                    Text("…more")
                        .fontWeight(.semibold)
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                }
                .font(.system(size: 12.5))
                .foregroundColor(theme.textSecondary)
                .lineLimit(1)
            }
            .buttonStyle(.plain)
        }
    }

    private var channelRow: some View {
        let channelId = playback.currentDetail?.channelId ?? playback.currentVideo?.channelId ?? ""
        let channelName = playback.currentDetail?.channelName ?? playback.currentVideo?.channelName ?? ""
        let isSub = library.isSubscribed(channelId: channelId)

        return HStack(spacing: 10) {
            Button {
                if !channelId.isEmpty { navigateChannelID = channelId }
            } label: {
                HStack(spacing: 10) {
                    CachedAsyncImage(url: playback.currentDetail?.channelAvatarURL ?? playback.currentVideo?.channelAvatarURL)
                        .frame(width: 36, height: 36)
                        .clipShape(Circle())
                    Text(channelName.isEmpty ? "Creator" : channelName)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                    if let subs = playback.currentDetail?.subscriberCountText, !subs.isEmpty {
                        Text(subs.replacingOccurrences(of: " subscribers", with: ""))
                            .font(.system(size: 12.5))
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            if !channelId.isEmpty {
                Button {
                    library.toggleSubscription(
                        channelId: channelId,
                        name: channelName,
                        avatarURL: playback.currentDetail?.channelAvatarURL ?? playback.currentVideo?.channelAvatarURL,
                        subscriberCountText: playback.currentDetail?.subscriberCountText ?? ""
                    )
                    playback.showToast(isSub ? "Unsubscribed" : "Subscribed")
                } label: {
                    Text(isSub ? "Subscribed" : "Subscribe")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(isSub ? theme.textPrimary : theme.subscribeText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(isSub ? theme.elevatedSurface : theme.subscribeBg)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var youtubeActionPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Authentic Segmented Like | Dislike Pill (Powered by Return YouTube Dislike!)
                HStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "hand.thumbsup")
                            .font(.system(size: 14, weight: .medium))
                        Text(likeLabel)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)

                    Rectangle()
                        .fill(theme.subtleBorder)
                        .frame(width: 1, height: 18)

                    HStack(spacing: 5) {
                        Image(systemName: "hand.thumbsdown")
                            .font(.system(size: 14, weight: .medium))
                        if settings.returnDislikeEnabled, let d = playback.dislikeInfo?.dislikes, d > 0 {
                            Text(Formatters.compactCount(d))
                                .font(.system(size: 13, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                }
                .foregroundColor(theme.textPrimary)
                .background(theme.elevatedSurface)
                .clipShape(Capsule())

                // Share (Native Share Sheet!)
                if let vid = playback.currentVideo?.id,
                   let shareURL = URL(string: settings.sanitizeShareLinks ? "https://youtu.be/\(vid)" : "https://www.youtube.com/watch?v=\(vid)") {
                    ShareLink(item: shareURL) {
                        pillLabel(icon: "arrowshape.turn.up.right", title: "Share")
                    }
                }

                // Download
                Button { showDownloadSheet = true } label: {
                    pillLabel(icon: "arrow.down.to.line", title: "Download")
                }

                // Save
                Button { showPlaylistPicker = true } label: {
                    pillLabel(icon: "bookmark", title: "Save")
                }

                // AI Summary
                Button { showAISummary = true } label: {
                    pillLabel(icon: "sparkles", title: "Summary")
                }

                // Audio-Only
                Button { playback.toggleAudioOnly() } label: {
                    pillLabel(icon: playback.isAudioOnly ? "video" : "headphones", title: playback.isAudioOnly ? "Video" : "Audio")
                }

                // Queue
                Button { showQueueSheet = true } label: {
                    pillLabel(icon: "text.line.first.and.arrowtriangle.forward", title: "Queue (\(playback.queue.count))")
                }

                // Timestamp
                Button {
                    guard let id = playback.currentVideo?.id else { return }
                    UIPasteboard.general.string = "https://youtu.be/\(id)?t=\(Int(playback.currentTime))"
                    playback.showToast("Copied link at \(Formatters.duration(playback.currentTime))")
                } label: {
                    pillLabel(icon: "clock", title: "Timestamp")
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private func pillLabel(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
        }
        .foregroundColor(theme.textPrimary)
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .background(theme.elevatedSurface)
        .clipShape(Capsule())
    }

    private var likeLabel: String {
        if let likes = playback.dislikeInfo?.likes, likes > 0 {
            return Formatters.compactCount(likes)
        }
        if let likes = playback.currentDetail?.likeCount, likes > 0 {
            return Formatters.compactCount(likes)
        }
        return "Like"
    }

    private func chaptersStrip(_ chapters: [VideoChapter]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chapters) { ch in
                    Button {
                        playback.seek(to: ch.startSeconds)
                    } label: {
                        HStack(spacing: 6) {
                            Text(Formatters.duration(ch.startSeconds))
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(theme.accentColor)
                            Text(ch.title)
                                .font(.caption.weight(.medium))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(theme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var commentsPreviewCard: some View {
        Button {
            showCommentsSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Comments")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(theme.textPrimary)
                    if !playback.cachedComments.isEmpty {
                        Text("\(playback.cachedComments.count)+")
                            .font(.system(size: 13))
                            .foregroundColor(theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundColor(theme.textSecondary)
                }

                if let top = playback.topCommentPreview {
                    HStack(alignment: .top, spacing: 8) {
                        CachedAsyncImage(url: top.authorAvatarURL)
                            .frame(width: 24, height: 24)
                            .clipShape(Circle())
                        Text(top.text)
                            .font(.system(size: 12.5))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                } else {
                    Text("Tap to read comments")
                        .font(.system(size: 12.5))
                        .foregroundColor(theme.textSecondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.elevatedSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func relatedFeed(edgeToEdge: Bool, compact: Bool) -> some View {
        let items = (playback.currentDetail?.relatedVideos ?? []).filter { !settings.shouldFilter(video: $0) }
        LazyVStack(spacing: compact ? 12 : 14) {
            ForEach(items) { video in
                VideoCardView(
                    video: video,
                    compact: compact,
                    edgeToEdge: edgeToEdge,
                    onSelect: { playback.play(video: video, expand: true) },
                    onChannelTap: { cid, _ in navigateChannelID = cid }
                )
            }
        }
    }

    // MARK: - Sheets

    private var descriptionSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(playback.currentDetail?.title ?? "")
                        .font(.headline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                    HStack(spacing: 12) {
                        if let v = playback.currentDetail?.viewCountText { Label(v, systemImage: "eye") }
                        if let d = playback.currentDetail?.publishedDateText { Label(d, systemImage: "calendar") }
                    }
                    .font(.caption)
                    .foregroundColor(theme.textSecondary)
                    Divider()
                    if let desc = playback.currentDetail?.description, !desc.isEmpty {
                        Text(desc)
                            .font(.subheadline)
                            .foregroundColor(theme.textPrimary)
                            .textSelection(.enabled)
                    } else {
                        Text("No description provided.").foregroundColor(theme.textSecondary)
                    }
                }
                .padding()
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Description")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showDescriptionSheet = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var commentsModalSheet: some View {
        NavigationStack {
            ScrollView {
                CommentsView(initialContinuation: playback.currentDetail?.commentsContinuation)
                    .padding()
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showCommentsSheet = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var playlistPickerSheet: some View {
        NavigationStack {
            List {
                if let video = playback.currentDetail?.asVideoItem ?? playback.currentVideo {
                    ForEach(library.playlists) { pl in
                        let inside = library.isInPlaylist(pl.id, videoId: video.id)
                        Button {
                            library.toggleVideo(video, inPlaylist: pl.id)
                            playback.showToast(inside ? "Removed from \(pl.name)" : "Saved to \(pl.name)")
                        } label: {
                            HStack {
                                Image(systemName: inside ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(inside ? theme.accentColor : .secondary)
                                VStack(alignment: .leading) {
                                    Text(pl.name).foregroundColor(.primary)
                                    Text("\(pl.videos.count) videos").font(.caption).foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Save video to…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPlaylistPicker = false } } }
        }
        .presentationDetents([.medium])
    }
}

private struct IdentifiedChannelID: Identifiable { let id: String }
