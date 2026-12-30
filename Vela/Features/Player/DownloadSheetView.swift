import SwiftUI

public struct DownloadSheetView: View {
    public let detail: VideoDetail
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var includeCaptions: Bool = true

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Download Captions / Subtitles (.vtt)", isOn: $includeCaptions)
                }

                let videoFormats = detail.formats.filter { $0.isMuxed && $0.isMP4Compatible }.sorted { $0.height > $1.height }
                Section("Video (MP4)") {
                    if videoFormats.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Direct MP4 stream not returned for this video.")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.primary)
                            Text("This happens when YouTube enforces PO-tokens/SABR on your IP or when using the Ad-Free Web Player. You can retry with a Google session cookie or configure an Invidious instance in Settings.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else {
                        ForEach(videoFormats) { fmt in
                            Button {
                                DownloadManager.shared.enqueueDownload(detail: detail, format: fmt, kind: .video, downloadCaptions: includeCaptions)
                                playback.showToast("Downloading \(fmt.displayName)…")
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "film.fill").foregroundColor(theme.accentColor)
                                    Text(fmt.displayName).foregroundColor(.primary)
                                    Spacer()
                                    if let sz = fmt.estimatedSizeText {
                                        Text(sz).font(.caption).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }

                let audioFormats = detail.formats.filter { $0.isAudioOnly && $0.isMP4Compatible }.sorted { $0.bitrate > $1.bitrate }
                if !audioFormats.isEmpty {
                    Section("Audio Only (M4A)") {
                        ForEach(audioFormats) { fmt in
                            Button {
                                DownloadManager.shared.enqueueDownload(detail: detail, format: fmt, kind: .audioOnly, downloadCaptions: includeCaptions)
                                playback.showToast("Downloading Audio…")
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "headphones").foregroundColor(theme.accentColor)
                                    Text(fmt.displayName).foregroundColor(.primary)
                                    Spacer()
                                    if let sz = fmt.estimatedSizeText {
                                        Text(sz).font(.caption).foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Download Offline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear {
                includeCaptions = settings.downloadCaptionsByDefault
            }
        }
        .presentationDetents([.medium, .large])
    }
}
