import SwiftUI

public struct MiniPlayerView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        if let video = playback.currentVideo {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? video.thumbnailURL)
                        .frame(width: 64, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(playback.currentDetail?.title ?? video.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(1)
                        Text(playback.currentDetail?.channelName ?? video.channelName)
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        playback.togglePlayPause()
                    } label: {
                        Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 34, height: 34)
                    }

                    Button {
                        playback.playNext()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 30, height: 34)
                    }

                    Button {
                        playback.stopAndDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 30, height: 34)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                // Live progress line
                GeometryReader { geo in
                    let ratio = playback.duration > 0 ? min(max(playback.currentTime / playback.duration, 0), 1) : 0
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.subtleBorder)
                        Rectangle()
                            .fill(theme.accentGradient)
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 2.5)
            }
            .background(.ultraThinMaterial)
            .background(theme.surface.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(theme.subtleBorder, lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    playback.isWatchPresented = true
                }
            }
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        if value.translation.height < -30 {
                            playback.isWatchPresented = true
                        } else if value.translation.height > 40 {
                            playback.stopAndDismiss()
                        }
                    }
            )
        }
    }
}
