import SwiftUI

public struct ChannelView: View {
    public let channelId: String
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme

    @State private var detail: ChannelDetail?
    @State private var selectedTab = 0
    @State private var isLoading = true
    @State private var selectedPlaylistID: String?

    public var body: some View {
        ScrollView {
            if isLoading && detail == nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
            } else if let ch = detail {
                VStack(alignment: .leading, spacing: 16) {
                    if let banner = ch.bannerURL {
                        CachedAsyncImage(url: banner)
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                            .clipped()
                    }

                    HStack(spacing: 14) {
                        CachedAsyncImage(url: ch.avatarURL)
                            .frame(width: 68, height: 68)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ch.name)
                                .font(.title3.weight(.bold))
                                .foregroundColor(theme.textPrimary)
                            Text([ch.handle, ch.subscriberCountText, ch.videoCountText].filter { !$0.isEmpty }.joined(separator: " • "))
                                .font(.caption)
                                .foregroundColor(theme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 14)

                    // Local Subscribe Button
                    let isSub = library.isSubscribed(channelId: ch.id)
                    Button {
                        library.toggleSubscription(
                            channelId: ch.id,
                            name: ch.name,
                            handle: ch.handle,
                            avatarURL: ch.avatarURL,
                            subscriberCountText: ch.subscriberCountText
                        )
                        playback.showToast(isSub ? "Unsubscribed" : "Subscribed locally")
                    } label: {
                        Text(isSub ? "Subscribed" : "Subscribe (No Account Needed)")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(isSub ? theme.textPrimary : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(isSub ? AnyShapeStyle(theme.elevatedSurface) : AnyShapeStyle(theme.accentGradient))
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 14)

                    if !ch.description.isEmpty {
                        Text(ch.description)
                            .font(.caption)
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(3)
                            .padding(.horizontal, 14)
                    }

                    Picker("Section", selection: $selectedTab) {
                        Text("Videos").tag(0)
                        Text("Shorts").tag(1)
                        Text("Playlists").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 14)

                    if selectedTab == 0 {
                        LazyVStack(spacing: 18) {
                            ForEach(ch.videos) { video in
                                VideoCardView(video: video, onSelect: { playback.play(video: video, expand: true) })
                            }
                        }
                        .padding(.horizontal, 14)
                    } else if selectedTab == 1 {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                            ForEach(ch.shorts) { s in
                                Button { playback.play(video: s, expand: true) } label: {
                                    CachedAsyncImage(url: s.thumbnailURL)
                                        .aspectRatio(9 / 16, contentMode: .fill)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(ch.playlists) { pl in
                                Button { selectedPlaylistID = pl.id } label: {
                                    HStack(spacing: 12) {
                                        CachedAsyncImage(url: pl.thumbnailURL)
                                            .frame(width: 112, height: 64)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(pl.title).font(.subheadline.weight(.semibold)).foregroundColor(theme.textPrimary).lineLimit(2)
                                            Text(pl.videoCountText).font(.caption).foregroundColor(theme.textSecondary)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }
                .padding(.bottom, 100)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(detail?.name ?? "Channel")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: Binding(
            get: { selectedPlaylistID != nil },
            set: { if !$0 { selectedPlaylistID = nil } }
        )) {
            if let pid = selectedPlaylistID {
                PlaylistView(playlistId: pid)
            }
        }
        .task {
            isLoading = true
            detail = try? await InnerTubeClient.shared.fetchChannel(channelId: channelId)
            isLoading = false
        }
    }
}
