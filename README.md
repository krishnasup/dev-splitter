# Dev Splitter (Personal Edition)

A **100% ad-free, zero-telemetry** iOS & Android video capture and lossless video-splitting app built with Flutter and native platform media engines (`AVFoundation` on iOS, `MediaExtractor` + `MediaMuxer` on Android).

## Features
- **One-Tap Capture Orb**: Tap to pull a video link directly from your clipboard or paste any URL.
- **Zero Ads & Zero Trackers**: No ad SDKs, no analytics, no in-app paywalls.
- **On-Device Lossless Video Splitter (`Split Lab`)**:
  - Social presets: `15s` (IG Story), `30s` (WhatsApp Status), `60s` (Reels/Shorts), `90s` (IG Reels), plus custom `5s–180s` segments.
  - Exact start/end **Range Trim** mode.
  - Uses native `AVAssetExportSession` (iOS) and `MediaExtractor`/`MediaMuxer` (Android) with zero external FFmpeg binary bloat.
- **Built-in Notch-Safe Player & Vault**: Play, scrub, adjust playback speed (`0.5x–2.0x`), auto-save to Photos/Gallery (`Dev Splitter` album), or share directly.
- **Hybrid Extraction Engine**:
  - **On-device**: Direct `.mp4`/`.mov`/`.m4v`/`.webm`, HLS `.m3u8` playlist segment downloader, X/Instagram/Facebook extractors, and HTML5/OpenGraph video stream parser.
  - **Optional Companion Engine (`backend/`)**: Run `yt-dlp` on your Mac/LAN/Tailscale for 1,000+ social platforms in up to 4K/HD or audio-only M4A.

## Running on Your Own Devices

### 1. Android (APK / USB)
```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
# Or install directly over USB:
flutter install
```

### 2. iPhone / iPad (Personal Xcode Run)
Since you have an Apple Development identity configured:
```bash
open ios/Runner.xcworkspace
# Select your iPhone in Xcode and press Cmd+R (Run), or:
flutter run --release
```

### 3. Optional Companion Engine (for Instagram / YouTube / TikTok / X)
```bash
cd backend
./start.sh
```
Then open **Dev Splitter → Engine** on your phone and enter `http://<YOUR_MAC_LAN_IP>:8787` (for example `http://192.168.1.25:8787`), then tap **Save & Test**.
