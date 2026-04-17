# YT Downloader

A minimal macOS app to download YouTube videos and audio using `yt-dlp` and `ffmpeg`.

![macOS](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License](https://img.shields.io/badge/license-MIT-green)

## Features

- **5 formats** — MP3, best quality video, 1080p, 720p, 480p
- **Playlist support** — downloads a single video by default; a checkbox appears automatically when a playlist URL is detected
- **Progress bar** — parsed in real time from `yt-dlp` output
- **Persistent output folder** — remembers your last destination across restarts
- **Dependency check** — warns at launch if `yt-dlp`, `ffmpeg` or `ffprobe` are missing
- **Selectable log** — full output from `yt-dlp` is selectable and copyable
- **Dynamic tool resolution** — finds `yt-dlp` and `ffmpeg` wherever they are installed (Homebrew, manual, `~/.local/bin`, etc.)

## Requirements

- macOS 13 Ventura or later
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [ffmpeg](https://ffmpeg.org/)

```bash
brew install yt-dlp ffmpeg
```

## Installation

### Option A — Xcode (recommended)

```bash
git clone <repo-url>
open YTDownloader.xcodeproj
```

Select **My Mac** as the run destination, then press **Cmd+R**.

To install to `/Applications`, go to **Product → Archive** or copy the built `.app` from the Xcode derived data folder.

### Option B — Build script

```bash
git clone <repo-url>
cd YTDownloader
./build-app.sh
cp -r YTDownloader.app /Applications/
```

Requires Swift toolchain (`xcode-select --install`).

## Project structure

```
YTDownloader/
├── YTDownloader.xcodeproj/       # Xcode project
├── Sources/YTDownloader/
│   ├── YTDownloaderApp.swift     # @main entry point
│   ├── ContentView.swift         # UI
│   └── DownloadManager.swift     # yt-dlp process wrapper
├── Info.plist
├── YTDownloader.entitlements     # sandbox disabled (required for subprocess)
├── Package.swift                 # SPM alternative
└── build-app.sh                  # CLI build + bundle script
```

## How it works

`DownloadManager` wraps `yt-dlp` as a `Process`, bridges its stdout/stderr to an `AsyncStream<String>`, and streams each line back to the UI on the `@MainActor`. Tool paths (`yt-dlp`, `ffmpeg`) are resolved dynamically at runtime — first via common directories, then via `zsh -lc which` as a fallback.

## License

MIT
