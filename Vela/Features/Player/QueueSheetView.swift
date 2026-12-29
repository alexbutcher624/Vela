import SwiftUI

public struct QueueSheetView: View {
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        NavigationStack {
            Group {
                if playback.queue.isEmpty {
                    EmptyStateCard(
                        icon: "list.bullet.rectangle",
                        title: "Queue is Empty",
                        message: "Long-press any video to add it to Play Next or your Queue."
                    )
                } else {
                    List {
                        ForEach(playback.queue) { item in
                            Button {
                                playback.removeFromQueue(id: item.id)
                                playback.play(video: item.video, expand: true)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    CachedAsyncImage(url: item.video.thumbnailURL)
                                        .frame(width: 96, height: 54)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.video.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(theme.textPrimary)
                                            .lineLimit(2)
                                        Text(item.video.channelName)
                                            .font(.caption)
                                            .foregroundColor(theme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            offsets.forEach { idx in
                                if playback.queue.indices.contains(idx) {
                                    playback.removeFromQueue(id: playback.queue[idx].id)
                                }
                            }
                        }
                        .onMove { from, to in
                            playback.moveQueue(fromOffsets: from, toOffset: to)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Up Next (\(playback.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !playback.queue.isEmpty {
                        Button("Clear", role: .destructive) { playback.clearQueue() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
