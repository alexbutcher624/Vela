import SwiftUI

public struct MiniPlayerView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        if let video = playback.currentVideo {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    CachedAsyncImage(url: playback.currentDetail?.thumbnailURL ?? video.thumbnailURL)
                        .frame(width: 96, height: 54)
                        .clipped()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(playback.currentDetail?.title ?? video.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(theme.textPrimary)
                            .lineLimit(1)
                        Text(playback.currentDetail?.channelName ?? video.channelName)
                            .font(.system(size: 12))
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        playback.togglePlayPause()
                    } label: {
                        Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 38, height: 42)
                    }

                    Button {
                        playback.stopAndDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 36, height: 42)
                    }
                    .padding(.trailing, 4)
                }

                // Authentic YouTube thin bottom progress bar
                GeometryReader { geo in
                    let ratio = playback.duration > 0 ? min(max(playback.currentTime / playback.duration, 0), 1) : 0
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.subtleBorder)
                        Rectangle()
                            .fill(theme.accentColor)
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 2)
            }
            .background(theme.surface)
            .overlay(alignment: .top) {
                Rectangle().fill(theme.subtleBorder).frame(height: 0.5)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
                    playback.isWatchPresented = true
                }
            }
            .gesture(
                DragGesture(minimumDistance: 18)
                    .onEnded { value in
                        if value.translation.height < -28 { playback.isWatchPresented = true }
                        else if value.translation.height > 36 { playback.stopAndDismiss() }
                    }
            )
        }
    }
}
