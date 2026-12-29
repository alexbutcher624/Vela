import SwiftUI

public struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        List {
            if downloads.items.isEmpty {
                Section {
                    EmptyStateCard(
                        icon: "arrow.down.to.line.circle",
                        title: "No Offline Downloads",
                        message: "Tap Download on any video to save video, audio-only M4A, and captions for offline playback."
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                ForEach(downloads.items) { item in
                    HStack(spacing: 12) {
                        ZStack {
                            if let thumbURL = downloads.localThumbnailURL(for: item) {
                                CachedAsyncImage(url: thumbURL)
                                    .frame(width: 100, height: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } else {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(theme.elevatedSurface)
                                    .frame(width: 100, height: 58)
                                    .overlay(
                                        Image(systemName: item.kind == .audioOnly ? "headphones" : "film")
                                            .foregroundColor(theme.accentColor)
                                    )
                            }
                            if item.kind == .audioOnly {
                                Image(systemName: "headphones.circle.fill")
                                    .font(.title3)
                                    .foregroundColor(.white)
                                    .shadow(radius: 3)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(2)

                            HStack(spacing: 6) {
                                Text(item.qualityLabel)
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(theme.accentColor)
                                if item.totalBytes > 0 {
                                    Text("• \(Formatters.byteCount(item.totalBytes))")
                                        .font(.caption2)
                                        .foregroundColor(theme.textSecondary)
                                }
                                if !item.localCaptionFileNames.isEmpty {
                                    Text("• CC")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(theme.success)
                                }
                            }

                            switch item.state {
                            case .downloading, .queued:
                                ProgressView(value: item.progress)
                                    .tint(theme.accentColor)
                            case .completed:
                                Text("Ready offline")
                                    .font(.caption2)
                                    .foregroundColor(theme.success)
                            case .failed:
                                Text(item.errorMessage ?? "Failed")
                                    .font(.caption2)
                                    .foregroundColor(theme.destructive)
                            case .cancelled:
                                Text("Cancelled")
                                    .font(.caption2)
                                    .foregroundColor(theme.textTertiary)
                            }
                        }

                        Spacer()

                        if item.state == .downloading {
                            Button { downloads.cancel(id: item.id) } label: {
                                Image(systemName: "stop.circle.fill").foregroundColor(theme.destructive)
                            }
                        } else if item.state == .failed || item.state == .cancelled {
                            Button { downloads.retry(id: item.id) } label: {
                                Image(systemName: "arrow.clockwise.circle.fill").foregroundColor(theme.accentColor)
                            }
                        } else if item.state == .completed, let url = downloads.localMediaURL(for: item) {
                            ShareLink(item: url) {
                                Image(systemName: "square.and.arrow.up").foregroundColor(theme.textSecondary)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if item.state == .completed {
                            playback.play(video: VideoItem(
                                id: item.videoId,
                                title: item.title,
                                channelName: item.channelName,
                                channelId: item.channelId,
                                durationSeconds: item.durationSeconds
                            ), expand: true)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            downloads.delete(id: item.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Downloads")
    }
}
