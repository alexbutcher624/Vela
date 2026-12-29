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
                        Text("No direct progressive MP4 stream returned for this video. Try Audio-Only or retry later.")
                            .font(.caption)
                            .foregroundColor(.secondary)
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
