import SwiftUI

public struct CacheManagerView: View {
    @EnvironmentObject private var cache: CacheManager
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var showCleanedAlert = false
    @State private var lastFreedText = ""

    private let bucketColors: [Color] = [
        Color(red: 1.00, green: 0.37, blue: 0.36),
        Color(red: 0.31, green: 0.55, blue: 1.00),
        Color(red: 0.12, green: 0.80, blue: 0.55),
        Color(red: 0.69, green: 0.36, blue: 1.00),
        Color(red: 1.00, green: 0.68, blue: 0.15)
    ]

    public var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Hero Storage Card
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Reclaimable Cache")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.textSecondary)
                            Text(Formatters.byteCount(cache.totalCacheBytes))
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundColor(theme.textPrimary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Free on Device")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.textSecondary)
                            Text(Formatters.byteCount(cache.deviceFreeBytes))
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(theme.success)
                        }
                    }

                    // Visual breakdown bar
                    GeometryReader { geo in
                        let denom = max(Double(cache.totalCacheBytes + cache.offlineDownloadsBytes), 1)
                        HStack(spacing: 2) {
                            ForEach(Array(cache.buckets.enumerated()), id: \.element.id) { idx, bucket in
                                if bucket.sizeBytes > 0 {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(bucketColors[idx % bucketColors.count])
                                        .frame(width: max(4, geo.size.width * CGFloat(Double(bucket.sizeBytes) / denom)))
                                }
                            }
                            if cache.offlineDownloadsBytes > 0 {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color.gray.opacity(0.6))
                                    .frame(width: max(4, geo.size.width * CGFloat(Double(cache.offlineDownloadsBytes) / denom)))
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: 10)
                    .background(theme.elevatedSurface)
                    .clipShape(Capsule())

                    // One-tap Clean All Cache button
                    Button {
                        let freed = cache.cleanAllCache()
                        lastFreedText = freed > 0
                            ? "Freed \(Formatters.byteCount(freed)). Your subscriptions, playlists, history, and offline downloads are untouched."
                            : "Everything is already spotless!"
                        showCleanedAlert = true
                        playback.showToast(freed > 0 ? "Cleaned \(Formatters.byteCount(freed))" : "Cache already clean")
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.body.weight(.bold))
                            Text("Clean All Cache")
                                .font(.body.weight(.bold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(theme.accentGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(18)
                .velaCard(cornerRadius: 18)

                // Individual Cache Buckets
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Cache Breakdown")
                            .font(.headline.weight(.bold))
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Button {
                            cache.refreshStats()
                        } label: {
                            Label("Rescan", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.accentColor)
                        }
                    }
                    .padding(.horizontal, 4)

                    ForEach(Array(cache.buckets.enumerated()), id: \.element.id) { idx, bucket in
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(bucketColors[idx % bucketColors.count].opacity(0.16))
                                    .frame(width: 40, height: 40)
                                Image(systemName: bucket.iconName)
                                    .foregroundColor(bucketColors[idx % bucketColors.count])
                                    .font(.body.weight(.semibold))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bucket.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(theme.textPrimary)
                                Text("\(bucket.subtitle) • \(bucket.itemCount) files")
                                    .font(.caption2)
                                    .foregroundColor(theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(Formatters.byteCount(bucket.sizeBytes))
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(theme.textPrimary)
                                Button("Clear") {
                                    let freed = cache.clearBucket(id: bucket.id)
                                    playback.showToast("Cleared \(Formatters.byteCount(freed))")
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundColor(bucket.sizeBytes > 0 ? theme.accentColor : theme.textTertiary)
                                .disabled(bucket.sizeBytes == 0)
                            }
                        }
                        .padding(12)
                        .velaCard(cornerRadius: 14)
                    }
                }

                // Offline Downloads (Separate Protected Section)
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title2)
                        .foregroundColor(.gray)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Offline Downloads (Protected)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.textPrimary)
                        Text("Not removed when cleaning cache")
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                    }
                    Spacer()
                    Text(Formatters.byteCount(cache.offlineDownloadsBytes))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                }
                .padding(14)
                .velaCard(cornerRadius: 14)

                // Auto-Clean Rules
                VStack(alignment: .leading, spacing: 12) {
                    Text("Automatic Maintenance")
                        .font(.headline.weight(.bold))
                        .foregroundColor(theme.textPrimary)
                        .padding(.horizontal, 4)

                    VStack(spacing: 0) {
                        Toggle(isOn: $settings.autoCleanCacheOnLaunch) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Clean on Launch")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(theme.textPrimary)
                                Text("Clears temp buffers & thumbnails on app start")
                                    .font(.caption2)
                                    .foregroundColor(theme.textSecondary)
                            }
                        }
                        .padding(14)

                        Divider().overlay(theme.subtleBorder)

                        HStack {
                            Text("Max Cache Size Limit")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(theme.textPrimary)
                            Spacer()
                            Picker("Limit", selection: $settings.maxCacheSizeMB) {
                                Text("100 MB").tag(100)
                                Text("250 MB").tag(250)
                                Text("500 MB").tag(500)
                                Text("1 GB").tag(1024)
                                Text("2 GB").tag(2048)
                            }
                            .pickerStyle(.menu)
                        }
                        .padding(14)
                    }
                    .velaCard(cornerRadius: 14)
                }
            }
            .padding(14)
            .padding(.bottom, 60)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Storage & Cache")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear { cache.refreshStats() }
        .alert("Cache Cleaned", isPresented: $showCleanedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lastFreedText)
        }
    }
}
