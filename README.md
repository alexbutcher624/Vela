# Vela

**Stream pure. Zero noise.**

Vela is a native **Swift + SwiftUI** YouTube client for **iOS 16+** and **iPadOS 16+**, designed from scratch with zero third-party dependencies. It combines the best ideas from **YouTube ReVanced Extended**, **NewPipe**, **LibreTube**, **YTLite / YouPro**, **SmartTubeIOS**, and **Opaline** into a calm, fast, privacy-first app built for both iPhone and iPad.

---

## Features

### Core Playback Experience
- **Ad-Free Native Playback** — Plays resolved public, non-DRM streams directly through `AVPlayer` with zero pre-roll, mid-roll, overlay, or feed ads (ad containers are also stripped in the JSON parser).
- **Multi-Client InnerTube Engine** — Pure Swift fallback chain across verified client profiles (`IOS` → `VISIONOS` → `ANDROID_VR` → `ANDROID` → `TVHTML5_SIMPLY_EMBEDDED_PLAYER`) plus an optional user-configured **Invidious** fallback URL.
- **Background Audio & Lock Screen Controls** — Full `AVAudioSession` background playback with Control Center, Lock Screen artwork, elapsed time, and headphone skip controls.
- **Native Picture-in-Picture (PiP)** — Automatic or on-demand PiP via `AVPictureInPictureController`.
- **Floating Mini Player** — Translucent glass mini player with live progress line, play/pause, next, close, swipe-up to expand, and swipe-down to dismiss.
- **Quality & Network Defaults** — Manual quality picker (HLS variants up to 4K + progressive MP4 + M4A audio-only) with separate automatic defaults for **Wi-Fi** and **Cellular** (`NWPathMonitor`).
- **Fine-Grained Speed Control** — 0.25× to 4.0× playback speeds.
- **Audio-Only Mode** — Switch any video into low-bandwidth audio-only listening with one tap.
- **Sleep Timer & Loop** — Pause playback automatically after 5–90 minutes, plus one-tap video looping.
- **Player Gestures** — Double-tap left/right to seek (5–30s configurable), vertical left swipe for brightness, vertical right swipe for volume, and pinch-to-zoom fill.
- **AirPlay Casting** — Native `AVRoutePickerView` right inside the player bar.

### SponsorBlock, Dislikes, DeArrow & Chapters
- **SponsorBlock Integration** — Supports all 8 categories (`sponsor`, `selfpromo`, `interaction`, `intro`, `outro`, `preview`, `music_offtopic`, `filler`) with per-category actions (**Auto-Skip**, **Skip Button**, **Show on Bar**, **Off**), colored segments drawn directly on the seek bar, Undo toast, and lifetime time-saved stats.
- **Return YouTube Dislike (RYD)** — Shows dislike counts and a subtle like/dislike ratio bar with 24-hour caching.
- **DeArrow (Optional)** — Community-submitted non-clickbait titles and thumbnails.
- **Chapters** — Parses structured InnerTube chapters and falls back to timestamp lists in descriptions, with tick marks on the seek bar and a scrollable chapter strip.
- **Live Captions / Subtitles** — Fetches JSON3/WebVTT/XML captions with adjustable font size and preferred language.

### In-App Clean Cache & Storage Manager
Accessible from **Settings → Storage & Clean Cache**, **Library**, and the **Home** toolbar:
- Visual segmented storage breakdown bar + device free space readout.
- Per-category inspection & one-tap clear:
  1. **Thumbnails & Avatars** (memory + disk cache)
  2. **API & Feed Cache** (`URLCache` + HTTP disk cache)
  3. **SponsorBlock, RYD & DeArrow Cache**
  4. **Player Buffers & Temp Files**
  5. **Incomplete Downloads**
- **One-Tap "Clean All Cache"** — Safely frees temporary storage while protecting your subscriptions, history, playlists, settings, and completed offline downloads.
- **Offline Downloads** shown in a separate protected section.
- **Automatic Maintenance** — Optional **Auto-Clean on Launch** and configurable **Max Cache Size Limit** (100 MB – 2 GB).

### Downloads & Offline Playback
- Download progressive **MP4 video** or **audio-only M4A** with optional **`.vtt` captions**, thumbnail, and chapter metadata sidecars.
- Live download queue with progress bars, cancel, retry, swipe-to-delete, and **Share/Export to Files**.
- Reopening any downloaded video automatically plays the **local offline copy**.

### Account-Optional Library & Social
- **Home**, **Shorts** (can be completely hidden in Settings), **Subscriptions**, **Search**, **Channels**, and **Playlists**.
- **Account-Free Subscriptions** powered by local storage and direct YouTube RSS feeds (`feeds/videos.xml`).
- **Subscription Groups** (Tech, Music, etc.) with horizontal channel strips and filter chips.
- **Import / Export** — Import Vela JSON, NewPipe JSON, or standard YouTube Takeout / FreeTube **OPML** files. Export subscriptions JSON to clipboard.
- **Local Watch History** with automatic resume position bars.
- **Watch Later**, **Favorites**, and unlimited custom **Local Playlists**.
- **Read-Only Comments** with pagination, pinned/creator badges, heart badges, and keyword filtering.
- **Optional Google Session Cookie** stored securely in iOS Keychain if you want personalized feeds.

### Design, Polish & AI Extras
- **4 Theme Modes**: System, Dark, **AMOLED Pure Black**, and Light.
- **6 Curated Accent Palettes**: Vela Coral, Prism Violet, Electric Blue, Mint Emerald, Solar Amber, Neon Rose.
- **Dual Custom App Icons**: Obsidian Glass (default dark + iOS 18 tinted) and selectable Pearl Glass (light).
- **Adaptive iPad Layout**: `NavigationSplitView` sidebar, multi-column video grids, and side-by-side player + Up Next watch screen.
- **AI Video Summarization (Optional)** — Bring your own free **Gemini API key** (stored in Keychain) to generate a concise overview, key takeaways, and highlight timestamps from video captions/descriptions.
- **Advanced Filtering** — Hide Shorts globally, hide comments/related videos, block specific channels, and filter feed/comments by blocked keywords.
- **URL Handling & Clipboard Detection** — Open `vela://watch?url=<youtube_url>` from Shortcuts/Safari, or copy any YouTube link and tap the floating Play prompt.
- **Optional Share Extension** — Included in the Xcode project (`VelaShareExtension`) for builds signed with multi-profile certificates.

---

## Project Structure

```text
Vela/
├── .github/workflows/build-ipa.yml   # Automated macOS CI → unsigned Vela.ipa + Vela-source.zip + Release
├── project.yml                       # XcodeGen specification (iOS 16+, iPhone & iPad Universal)
├── Config/Local.xcconfig.example     # Optional custom bundle ID & Team ID template
├── Vela/
│   ├── App/                          # VelaApp, AppState, adaptive RootView
│   ├── Core/
│   │   ├── Models/                   # Video, Stream, SponsorBlock, RYD, DeArrow, Library, Cache models
│   │   ├── Config/                   # AppSettings, Theme design system
│   │   ├── Networking/               # HTTPClient, ad-stripping JSON helpers
│   │   ├── API/                      # InnerTubeProfiles (2026), Parser, Client, Keychain, GoogleAuth
│   │   ├── Services/                 # SponsorBlock, Dislike, DeArrow, Captions, AISummary, Network, ImageCache, CacheManager
│   │   ├── Playback/                 # PlaybackManager (AVPlayer, PiP, Background Audio, Remote Commands, Queue)
│   │   └── Storage/                  # LibraryStore (local JSON + OPML), DownloadManager
│   ├── Features/
│   │   ├── Components/               # VideoCardView, CachedAsyncImage, AirPlayPicker, Toast, Skeletons
│   │   ├── Home/                     # HomeView
│   │   ├── Shorts/                   # ShortsView
│   │   ├── Subscriptions/            # SubscriptionsView
│   │   ├── Search/                   # SearchView (autocomplete, filters, direct URL open)
│   │   ├── Channel/                  # ChannelView
│   │   ├── Playlist/                 # PlaylistView
│   │   ├── Library/                  # LibraryView, DownloadsView, CacheManagerView
│   │   ├── Player/                   # VideoPlayerView, WatchView, MiniPlayerView, Queue, Comments, Download & AI Summary sheets
│   │   └── Settings/                 # SettingsView
│   └── Resources/                    # Assets.xcassets (Light/Dark/Tinted icons), Info.plist, PrivacyInfo.xcprivacy
└── VelaShareExtension/               # Optional Share Extension target ("Open in Vela")
```

---

## Downloads

Get the latest pre-built files from the **Releases** page (or **Actions → Artifacts**) of this repository:
- `Vela-unsigned.ipa` — Single-bundle unsigned iOS/iPadOS app ready for sideloading.
- `Vela-source.zip` — Complete source code and Xcode project (`Vela.xcodeproj` + `project.yml`).

---

## Sideloading Guide

Because `Vela-unsigned.ipa` is built as a clean, single-bundle unsigned IPA with **zero external framework dependencies**, it works smoothly with all standard iOS sideloaders.

### 1. SideStore / AltStore (Free Apple ID)
1. Download `Vela-unsigned.ipa` onto your iPhone or iPad.
2. Open **SideStore** or **AltStore** → go to **My Apps**.
3. Tap the **+** button in the top-left corner and select `Vela-unsigned.ipa`.
4. Wait for signing and installation (takes ~15–30 seconds).
5. On first launch, if prompted, trust your profile under **Settings → General → VPN & Device Management**.
6. Refresh every 7 days inside SideStore/AltStore.

### 2. LiveContainer (Run Without Using an App Slot)
1. Install **LiveContainer** (or **LiveContainer + SideStore**).
2. Open LiveContainer → tap **+** → select `Vela-unsigned.ipa`.
3. Vela installs inside LiveContainer and launches instantly with full audio and playback support.

### 3. eSign / Feather (Custom Certificate)
1. Import `Vela-unsigned.ipa` into **eSign** or **Feather** using your valid development/distribution `.p12` certificate and `.mobileprovision` profile.
2. Optionally customize the **Bundle Identifier** (e.g., `com.yourname.vela`) and **App Name**.
3. Tap **Signature** → **Install**.

### 4. Xcode (Direct Self-Signing)
1. Download and extract `Vela-source.zip` (or clone this repo).
2. On macOS with Xcode 16+:
   ```bash
   brew install xcodegen   # if you want to regenerate from project.yml
   xcodegen generate
   open Vela.xcodeproj
   ```
3. Select the **Vela** target → **Signing & Capabilities** → choose your Apple ID / Team and a unique Bundle Identifier.
4. Connect your iPhone/iPad and press **Run (`⌘R`)**.

*(Note: For the optional **VelaShareExtension**, enable it under Xcode or sign both targets with matching provisioning profiles. On free Apple ID sideloads, the main single-bundle `Vela.ipa` plus clipboard detection / `vela://` deep link Shortcut gives the smoothest setup.)*

---

## Building Unsigned IPA Manually (macOS)

```bash
brew install xcodegen
xcodegen generate --spec project.yml

xcodebuild archive \
  -project Vela.xcodeproj \
  -scheme Vela \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Vela.xcarchive \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  AD_HOC_CODE_SIGNING_ALLOWED=YES

mkdir -p build/Payload
cp -R build/Vela.xcarchive/Products/Applications/Vela.app build/Payload/Vela.app
(cd build && zip -r Vela-unsigned.ipa Payload)
```

---

## Optional Setup

- **AI Video Summaries**: Create a free API key at Google AI Studio, then open **Vela → Settings → Enhancements & AI → Gemini API Key**. Keys are stored solely in your device's iOS Keychain.
- **Invidious Fallback Instance**: In **Settings → Region, Fallback & Account**, you can optionally enter a self-hosted or public Invidious instance URL as a backup resolver.
- **Open Links from Safari**: Create a tiny Apple Shortcut with action *"Open URLs"* → `vela://watch?url=[Shortcut Input]` and enable *Show in Share Sheet*.

---

## Notes & Scope

- Vela plays **public, non-DRM** streams exposed via YouTube's standard client responses and does **not** circumvent DRM.
- Because YouTube periodically updates client profiles, client constants are isolated cleanly in `Vela/Core/API/InnerTubeProfiles.swift` for quick updates.
- Vela is an independent open-source project and is not affiliated with, endorsed by, or connected to Google or YouTube.

## License

SPDX-License-Identifier: **GPL-3.0-or-later**
