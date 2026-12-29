import SwiftUI
import UIKit

public struct WatchView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.velaTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showDescription = false
    @State private var showDownloadSheet = false
    @State private var showQueueSheet = false
    @State private var showAISummary = false
    @State private var showPlaylistPicker = false
    @State private var showChapters = false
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
        .sheet(isPresented: $showDownloadSheet) {
            if let d = playback.currentDetail {
                DownloadSheetView(detail: d)
            }
        }
        .sheet(isPresented: $showQueueSheet) { QueueSheetView() }
        .sheet(isPresented: $showAISummary) {
            if let d = playback.currentDetail {
                AISummarySheetView(detail: d)
            }
        }
        .sheet(isPresented: $showPlaylistPicker) {
            playlistPickerSheet
        }
        .sheet(item: Binding(
            get: { navigateChannelID.map { IdentifiedString(id: $0) } },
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
                VStack(alignment: .leading, spacing: 16) {
                    metadataSection
                    actionBar
                    if let chapters = playback.currentDetail?.chapters, !chapters.isEmpty {
                        chaptersCard(chapters)
                    }
                    if !settings.hideComments {
                        commentsCard
                    }
                    if !settings.hideRelatedVideos {
                        relatedVideosSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .padding(.bottom, 32)
            }
        }
    }

    private var iPadWatchLayout: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 0) {
                VideoPlayerView(
                    onDismiss: { playback.isWatchPresented = false },
                    onToggleFullscreen: { playback.isFullscreen = true }
                )
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        metadataSection
                        actionBar
                        if let chapters = playback.currentDetail?.chapters, !chapters.isEmpty {
                            chaptersCard(chapters)
                        }
                        if !settings.hideComments {
                            commentsCard
                        }
                    }
                    .padding(.vertical, 14)
                }
            }
            .frame(maxWidth: .infinity)

            if !settings.hideRelatedVideos {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Up Next")
                            .font(.headline)
                            .foregroundColor(theme.textPrimary)
                            .padding(.top, 14)
                        relatedVideosList(compact: true)
                    }
                    .padding(.trailing, 4)
                    .padding(.bottom, 32)
                }
                .frame(width: 340)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Sections

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(playback.currentDetail?.title ?? playback.currentVideo?.title ?? "")
                .font(.title3.weight(.bold))
                .foregroundColor(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { withAnimation { showDescription.toggle() } }

            // Views, Date, Source Client Badge
            HStack(spacing: 8) {
                if let views = playback.currentDetail?.viewCountText, !views.isEmpty {
                    Text(views)
                }
                if let date = playback.currentDetail?.publishedDateText, !date.isEmpty {
                    Text("• \(date)")
                }
                if let src = playback.currentDetail?.sourceClient, !src.isEmpty {
                    Text(src)
                        .font(.caption2.weight(.bold))
                        .foregroundColor(theme.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.accentColor.opacity(0.14))
                        .clipShape(Capsule())
                }
                Spacer()
            }
            .font(.caption)
            .foregroundColor(theme.textSecondary)

            // Return YouTube Dislike Ratio Bar
            if settings.returnDislikeEnabled, let votes = playback.dislikeInfo {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(Formatters.compactCount(votes.likes), systemImage: "hand.thumbsup.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Label(Formatters.compactCount(votes.dislikes), systemImage: "hand.thumbsdown.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(theme.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.elevatedSurface)
                            Capsule()
                                .fill(theme.accentGradient)
                                .frame(width: geo.size.width * votes.likeRatio)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.top, 2)
            }

            // Channel Row + Local Subscribe Button
            let channelId = playback.currentDetail?.channelId ?? playback.currentVideo?.channelId ?? ""
            let channelName = playback.currentDetail?.channelName ?? playback.currentVideo?.channelName ?? ""
            let isSub = library.isSubscribed(channelId: channelId)

            HStack(spacing: 12) {
                Button {
                    if !channelId.isEmpty { navigateChannelID = channelId }
                } label: {
                    HStack(spacing: 10) {
                        CachedAsyncImage(url: playback.currentDetail?.channelAvatarURL ?? playback.currentVideo?.channelAvatarURL)
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(channelName.isEmpty ? "Creator" : channelName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(1)
                            if let subs = playback.currentDetail?.subscriberCountText, !subs.isEmpty {
                                Text(subs)
                                    .font(.caption)
                                    .foregroundColor(theme.textSecondary)
                            }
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
                        playback.showToast(isSub ? "Unsubscribed" : "Subscribed locally")
                    } label: {
                        Text(isSub ? "Subscribed" : "Subscribe")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(isSub ? theme.textPrimary : .white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(isSub ? AnyShapeStyle(theme.elevatedSurface) : AnyShapeStyle(theme.accentGradient))
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.top, 4)

            if showDescription, let desc = playback.currentDetail?.description, !desc.isEmpty {
                Text(desc)
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .velaCard(cornerRadius: 12)
                    .textSelection(.enabled)
            }
        }
    }

    private var actionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                actionPill(icon: "arrow.down.circle.fill", title: "Download") {
                    showDownloadSheet = true
                }
                actionPill(icon: "sparkles", title: "AI Summary") {
                    showAISummary = true
                }
                actionPill(
                    icon: playback.isAudioOnly ? "headphones.circle.fill" : "headphones",
                    title: playback.isAudioOnly ? "Video" : "Audio"
                ) {
                    playback.toggleAudioOnly()
                }
                actionPill(icon: "plus.square.on.square", title: "Save") {
                    showPlaylistPicker = true
                }
                actionPill(icon: "list.bullet", title: "Queue (\(playback.queue.count))") {
                    showQueueSheet = true
                }
                actionPill(icon: "square.and.arrow.up", title: "Share") {
                    guard let id = playback.currentVideo?.id else { return }
                    let urlStr = settings.sanitizeShareLinks
                        ? "https://youtu.be/\(id)"
                        : "https://www.youtube.com/watch?v=\(id)"
                    UIPasteboard.general.string = urlStr
                    playback.showToast("Copied clean link")
                }
                actionPill(icon: "clock", title: "Timestamp") {
                    guard let id = playback.currentVideo?.id else { return }
                    let sec = Int(playback.currentTime)
                    UIPasteboard.general.string = "https://youtu.be/\(id)?t=\(sec)"
                    playback.showToast("Copied link at \(Formatters.duration(playback.currentTime))")
                }
            }
        }
    }

    private func actionPill(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundColor(theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(theme.elevatedSurface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(theme.subtleBorder, lineWidth: 1))
        }
    }

    private func chaptersCard(_ chapters: [VideoChapter]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation { showChapters.toggle() }
            } label: {
                HStack {
                    Label("Chapters (\(chapters.count))", systemImage: "list.number")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                    Image(systemName: showChapters ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                }
            }
            if showChapters {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(chapters) { ch in
                            Button {
                                playback.seek(to: ch.startSeconds)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(Formatters.duration(ch.startSeconds))
                                        .font(.caption2.monospacedDigit().weight(.bold))
                                        .foregroundColor(theme.accentColor)
                                    Text(ch.title)
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(theme.textPrimary)
                                        .lineLimit(2)
                                }
                                .padding(10)
                                .frame(width: 150, alignment: .leading)
                                .background(theme.elevatedSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .velaCard(cornerRadius: 14)
    }

    private var commentsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation { showCommentsSheet.toggle() }
            } label: {
                HStack {
                    Label("Comments", systemImage: "bubble.left.and.bubble.right.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                    Image(systemName: showCommentsSheet ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(theme.textSecondary)
                }
            }
            if showCommentsSheet {
                CommentsView(initialContinuation: playback.currentDetail?.commentsContinuation)
            }
        }
        .padding(12)
        .velaCard(cornerRadius: 14)
    }

    private var relatedVideosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Related Videos")
                .font(.headline.weight(.bold))
                .foregroundColor(theme.textPrimary)
            relatedVideosList(compact: false)
        }
    }

    @ViewBuilder
    private func relatedVideosList(compact: Bool) -> some View {
        let items = (playback.currentDetail?.relatedVideos ?? []).filter { !settings.shouldFilter(video: $0) }
        LazyVStack(spacing: compact ? 12 : 18) {
            ForEach(items) { video in
                VideoCardView(
                    video: video,
                    compact: compact,
                    onSelect: { playback.play(video: video, expand: true) },
                    onChannelTap: { cid, _ in navigateChannelID = cid }
                )
            }
        }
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
            .navigationTitle("Save to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showPlaylistPicker = false } }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct IdentifiedString: Identifiable {
    let id: String
}
