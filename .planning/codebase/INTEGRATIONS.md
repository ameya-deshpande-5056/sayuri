</Technology Stack>
<External Integrations>
**Analysis Date:** 2026-12-10

## APIs & External Services

**Online Metadata & Artwork (`lib/features/tags/data/metadata_providers.dart`):**
- **iTunes Search API** (`https://itunes.apple.com/search`) - Keyless track metadata, album cover art (`artworkUrl100` upgraded to `600x600`), and artist portrait lookups (`ItunesProvider`, `ItunesArtistProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Deezer API** (`https://api.deezer.com/search`) - Keyless track metadata and album `cover_xl` artwork lookups (`DeezerProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **MusicBrainz WS/2** (`https://musicbrainz.org/ws/2/recording`) - Keyless recording/release metadata lookup with `User-Agent: Sayuri/1.0 (https://github.com/sayuri-player)` and 503/429 retry (`MusicBrainzProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Cover Art Archive** (`https://coverartarchive.org/release/<releaseId>/front-500`) - Front cover art by MusicBrainz release ID (`coverArtUrl`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Wikipedia API & REST v1** (`https://en.wikipedia.org/w/api.php`, `https://en.wikipedia.org/api/rest_v1/page/summary/...`) - Keyless artist biography extract (CC-BY-SA) (`WikipediaArtistProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Wikidata SPARQL** (`https://query.wikidata.org/sparql`) - Keyless artist `wdt:P18` portrait lookup by English `rdfs:label` (`WikidataArtistProvider`); upgrades `http://` Commons URLs to `https://`
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Last.fm API** (`https://ws.audioscrobbler.com/2.0/`) - Optional `artist.getInfo` and `track.getInfo` lookups (`LastFmArtistProvider`, `LastFmProvider`); skipped with zero network calls when key is empty
  - SDK/Client: `http` (`http.Client`)
  - Auth: User-supplied `lastfmApiKey` stored in `AppSettings` (`lib/core/settings/app_settings.dart`)

**Online Lyrics (`lib/features/lyrics/data/lyrics_providers.dart`):**
- **LRCLIB** (`https://lrclib.net/api/get`) - Keyless synced (`.lrc`) and plain lyrics lookup (`LrclibProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **NetEase Cloud Music** (`https://music.163.com/api/search/get/web`, `https://music.163.com/api/song/lyric`) - Keyless search and LRC lyrics lookup (`NeteaseProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)
- **Kugou** (`https://mobilecdn.kugou.com/api/v3/search/song`, `https://krcs.kugou.com/search`, `https://lyrics.kugou.com/download`) - Keyless search, candidate lookup, and base64-decoded LRC lyrics (`KugouProvider`)
  - SDK/Client: `http` (`http.Client`)
  - Auth: None (keyless)

**Local Network Casting (`lib/features/cast/`):**
- **Google Cast / Chromecast** - Device discovery, session lifecycle, reconnection policy (3 attempts in `lib/features/cast/data/cast_controller.dart`), and playback mirroring on Android and iOS
  - SDK/Client: `flutter_chrome_cast` (`^1.5.0`)
  - Local HTTP Media Server: `CastMediaServer` (`lib/features/cast/data/cast_media_server.dart`) binds `dart:io` `HttpServer` on `InternetAddress.anyIPv4` random port (`0`) to serve the active audio file with HTTP `Range` byte-range support to the Cast receiver

**Native OS Platform Channels (`lib/` ↔ native runners):**
- `com.sayuri/playback` - Bidirectional Flutter↔Android/Desktop bridge (`lib/features/player/data/playback_channel.dart`, `lib/features/player/data/native_media_session.dart`, `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackBridge.kt`, `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt`) for playback state, MediaSession/Android Auto library browsing, scoped tag writes (`lib/features/tags/data/scoped_tag_writer.dart`), and MediaStore scanning (`MediaStoreScanner.kt`)
- `com.sayuri/ios-playback` - Flutter↔iOS playback state and remote command bridge (`lib/features/player/data/native_media_session.dart`, `ios/Runner/AppDelegate.swift`)
- `com.sayuri/external_player` - Dedicated channel for external audio file intents (`lib/features/external/presentation/external_player_page.dart`, `android/app/src/main/kotlin/com/sayuri/sayuri/ExternalPlayerActivity.kt`)
- Now-playing widget channels (`lib/features/player/data/now_playing_widget.dart`, `ios/Runner/NowPlayingWidgetBridge.swift`, `macos/Runner/NowPlayingBridge.swift`, `windows/runner/now_playing.cpp`, `android/app/src/main/kotlin/com/sayuri/sayuri/SayuriWidgetProvider.kt`)

## Data Storage

**Databases:**
- **SQLite** (local on-disk database `sayuri.sqlite` in `getApplicationSupportDirectory()`)
  - Connection: `SayuriDatabase.openDefault()` in `lib/core/database/sayuri_database.dart` (uses `NativeDatabase.createInBackground`)
  - Client: `drift` (`2.31.0`) raw-SQL `GeneratedDatabase` (no codegen) backed by `sqlite3` (`2.9.4`) and `sqlite3_flutter_libs` (`0.5.24`)

**File Storage:**
- Local filesystem only:
  - Audio library files scanned from user-selected folders, Android `MediaStore`, or iOS app `Documents` (`UIFileSharingEnabled` in `ios/Runner/Info.plist`)
  - Sidecar lyrics (`.lrc`, `.ttml`) read/written next to audio files (`LyricsFileStore` in `lib/features/lyrics/data/lyrics_providers.dart`)
  - Embedded tag/cover-art edits (`lib/features/tags/data/tag_io.dart`, `lib/features/tags/data/vorbis_tag_writer.dart`)
  - JSON backups written to `<Documents>/sayuri-backups/sayuri-backup-<timestamp>.json` (pruned to 5 newest in `lib/features/backup/data/scheduled_backup.dart`)
  - User preferences in `SharedPreferences` (`lib/core/settings/settings_controller.dart`)

**Caching:**
- In-memory / local app support cache for resized embedded cover art (`image` package) and artwork overrides (`artwork_overrides` table in `lib/core/database/sayuri_database.dart`)

## Authentication & Identity

**Auth Provider:**
- None — Sayuri is an offline-first local music player with no user accounts or login flow.
- Optional personal `lastfmApiKey` in `AppSettings` (`lib/core/settings/app_settings.dart`) for Last.fm API requests.

## Monitoring & Observability

**Error Tracking:**
- None (no Sentry, Crashlytics, or remote telemetry SDKs)

**Logs:**
- Local stdout/platform debug logging only

## CI/CD & Deployment

**Hosting:**
- GitHub Releases — builds and attaches multi-platform binaries/packages on `v*` tag push or manual `workflow_dispatch` (`.github/workflows/release.yml`, `packaging/README.md`)

**CI Pipeline:**
- GitHub Actions (`.github/workflows/release.yml`):
  - `validate` (`ubuntu-latest`): `tool/validate_release_surface.py`, `actionlint`, `shellcheck`, `flutter analyze`, `flutter test`
  - `android` (`ubuntu-latest`): Java 17, universal + ABI-split APKs signed with release keystore
  - `ios` (`macos-15`): CocoaPods + `tool/configure_widget_targets.rb` + `tool/check_ios_widget_phases.py` -> unsigned `.ipa`
  - `linux` (`ubuntu-latest`): `nfpm` (`.deb`, `.rpm`), `packaging/arch/build-pkg.sh` (`.pkg.tar.zst`), `packaging/appimage/build-appimage.sh` (`.AppImage`), `flatpak-builder` (`.flatpak`), `.tar.gz`
  - `windows` (`windows-latest`): Inno Setup (`-setup.exe`) and portable `.zip`
  - `macos` (`macos-15`): `.dmg` and `.zip` (ad-hoc signed)
  - `publish`: attaches artifacts and `SHA256SUMS-*.txt` to GitHub Release

## Environment Configuration

**Required env vars:**
- Local build: `flutter.sdk` in `android/local.properties` (untracked)
- CI release signing (Android): `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` in GitHub repository secrets (`.github/workflows/release.yml`, `packaging/README.md`)
- Runtime: No environment variables required; optional `lastfmApiKey` configured in-app via `AppSettings`

**Secrets location:**
- GitHub Actions repository secrets (`ANDROID_KEYSTORE_*`) written to `android/key.properties` during CI (`android/app/build.gradle.kts`)
- Local release keystore file `sayuri-release.jks` present in workspace root (excluded from inspection)

## Webhooks & Callbacks

**Incoming:**
- None (local `CastMediaServer` HTTP endpoint only serves the active track to Chromecast on the LAN)

**Outgoing:**
- None

---

*Integration audit: 2026-12-10*
