# Horizon

Horizon is an offline-first music player for iPhone and iPad, built with SwiftUI, SwiftData, AVAudioEngine, and SFBAudioEngine. It is distributed as an unsigned `.ipa` for AltStore, SideStore, Sideloadly, and TrollStore.

## What is in the app

- **Library** — import audio files or whole folders from Files, iCloud Drive, an external USB-C drive, or a cloud provider app. Choose **Copy into Horizon** or **Link in Place** with security-scoped bookmarks. Linked tracks show **Drive Disconnected** when a folder is unavailable, with a relink tool in Import.
- **Playback** — SFBAudioEngine decodes FLAC, ALAC, WAV, AIFF, CAF, MP3, AAC/M4A, M4B, Ogg Vorbis, Opus, APE, WavPack, Musepack, TTA, DSF/DFF and other SFBAudioEngine formats. Formats Core Audio cannot open directly are decoded once to FLAC by SFBAudioEngine on import. SACD `.iso` images are skipped with an explanation.
- **Background & Lock Screen** — background audio, Lock Screen/Control Center controls, AirPlay route picker, configurable Lock Screen buttons (Previous/Next or skip interval), privacy mode to hide artwork and titles, and interruption/route-change handling.
- **Now Playing** — artwork-first screen with swipe-to-skip, drag-to-dismiss, live FFT spectrum visualizer from a real audio tap, real cached waveform peak scrubber with fine vertical scrubbing, A–B markers, System volume slider, favorite, star rating, Signal Path Inspector, Speed & Pitch, and Sleep Timer with 20-second fade-out.
- **Queue** — separate Up Next (manual), Playing From (context), and History; Play Next, Add to Queue, reorder, remove, Clear Queue with Undo, and Save Queue as Playlist. Smart Shuffle can avoid back-to-back artists and weight unplayed or higher-rated tracks.
- **Playlists** — create, rename, pin, add/edit notes, reorder, remove, custom cover mosaic from tracks, and an "In Playlists" add sheet. Smart playlists include built-in Favorites, Most Played, Recently Added, and Hi-Res/Lossless plus a custom rule builder. Statistics cover listening time, plays, skip count, completion rate, 14-day timeline, top songs/artists/albums, JSON/CSV export, and reset.
- **Albums** — browse by Album, Artist, Genre, Composer, and hierarchical Folder, with search and multi-disc/track ordering.
- **Import** — multi-file picker, folder import (Copy or Link), duplicate skipping, progress/cancel, error log, sidecar artwork (`cover.jpg`, `folder.jpg`, `front.png`) and sidecar `.lrc`, plus a PIN-protected local Wi-Fi upload page with QR code for computers and Android phones on the same network.
- **Synced lyrics** — priority order manual/tap-synced, embedded, sidecar `.lrc`, cached, then LRCLIB lookup when Auto Search is enabled. Standard LRC, Enhanced LRC word timestamps, original/translation stacked view, tap line to seek, auto-scroll pause with Resync pill, timing offset (−10 to +10 s in 0.1 s steps), Tap-to-Sync editor, lyric search with version picker, `.lrc` export, and shareable PNG lyric cards.
- **Audio DSP** — 10-band graphic EQ with preamp, built-in and custom presets, preset export, AutoEQ `GraphicEQ`/`ParametricEQ` `.txt` import, ReplayGain track/album/off with fallback gain and peak clipping prevention, playback speed 0.5×–2× with pitch preservation, independent pitch shift, balance, app output ceiling, and per-track sleep options.
- **Backup & restore** — portable JSON backup of playlists, smart rules, favorites, ratings, play/skip counts, history, lyrics edits/offsets, bookmarks, A–B loops, EQ presets, and settings. Restores match tracks by filename, duration, title, and artist (never UUIDs or sandbox paths), plus automatic local snapshots kept in Application Support.
- **Diagnostics** — local import/playback/error log with export, storage breakdown, cache cleaner, missing-track scan, and corrupt-file scanner.

## Requirements

- iOS 17.0 or newer (iPhone and iPad)
- Xcode with the iOS 17 SDK or newer
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- No Apple Developer account is required to download the unsigned build from GitHub Actions.

## Get the unsigned IPA

Every push to `main` runs the **Build unsigned IPA** workflow.

1. Open the repository's **Actions** tab.
2. Select the latest **Build unsigned IPA** run on `main`.
3. Download the **Horizon-unsigned-ipa** artifact.
4. Unzip it to get `dist/Horizon-unsigned.ipa` and `dist/Horizon-unsigned.ipa.sha256`.

The workflow runs the unit tests, builds the app for `iphoneos` with code signing disabled, packages `Payload/Horizon.app` into `Horizon-unsigned.ipa`, verifies the archive, and uploads the IPA plus its checksum. Artifacts expire after 14 days.

## Build locally

```bash
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild test \
  -project Horizon.xcodeproj \
  -scheme Horizon \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO
```

To produce an unsigned device build locally:

```bash
xcodebuild build \
  -project Horizon.xcodeproj \
  -scheme Horizon \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_IDENTITY=""

mkdir -p Payload
ditto build/DerivedData/Build/Products/Release-iphoneos/Horizon.app Payload/Horizon.app
zip -qry Horizon-unsigned.ipa Payload
rm -rf Payload
```

## Sideloading

All of these tools re-sign the unsigned IPA with your own certificate or Apple ID, so the bundle identifier may change on install. Horizon always reads its identifier from `Bundle.main` and never compares it against a hardcoded value. Free Apple IDs expire after 7 days.

### AltStore

1. Install AltServer and AltStore on your device.
2. Connect the device to the same Wi-Fi network as AltServer.
3. In AltStore, tap **My Apps** → **+** and choose `Horizon-unsigned.ipa`.
4. Refresh from AltStore before the 7-day expiry.

### SideStore

1. Set up SideStore and its pairing file.
2. Open SideStore → **My Apps** → **+** and select `Horizon-unsigned.ipa`.
3. Refresh on-device before expiry.

### Sideloadly

1. Install Sideloadly on a Mac or Windows PC and connect your device.
2. Drag `Horizon-unsigned.ipa` into Sideloadly.
3. Enter your Apple ID and let Sideloadly sign and install.

### TrollStore

On supported iOS versions with TrollStore installed, open TrollStore → **+** and choose `Horizon-unsigned.ipa`.

## Known limits

- iOS does not give apps control over hardware volume or guarantee bit-perfect output through AVAudioEngine. Horizon's output ceiling applies to the app's own mix.
- DSD and formats Core Audio cannot open directly are decoded once to FLAC inside the app on import. SACD `.iso` is not supported.
- Playback currently plays one track at a time through SFBAudioEngine's AVAudioEngine graph rather than pre-enqueueing the next decoder for sample-exact cross-track gapless playback.
- The Wi-Fi upload server runs only while Horizon is in the foreground and cannot keep serving after iOS suspends the app.
- Tag edits are stored in Horizon's library database; original files are not rewritten.
- There are no App Groups, CloudKit, Push, CarPlay, widgets, Live Activities, SMB/WebDAV, Apple Music export, MultipeerConnectivity, or cloud OAuth in this core free-certificate build.
- Local-network and Files import behavior depends on the device's iOS version and installed File Provider extensions.
