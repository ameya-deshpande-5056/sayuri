# Test Results & Verification Ledger

Last updated: 2026-12-10 (host: Linux x86_64; no physical Android device attached via `adb`).

## Automated Unit & Widget Tests

| Category | Test File | Scope & Status |
| --- | --- | --- |
| Lyrics provider fallback & validation | `test/lyrics_provider_fallback_test.dart`, `test/lyrics_provider_error_test.dart` | Pass: LRCLIB `/api/get` + `/api/search`, NetEase candidate matching, Kugou ms duration + base64, fallback on null/timeout/429/malformed JSON, cache preservation, deduplication, stale cancellation |
| Audio-only media indexing & DB cleanup | `test/audio_only_indexing_test.dart`, `test/database_migration_test.dart` | Pass: MP3/FLAC/WAV/AAC/M4A/OGG/OPUS/extensionless audio accepted; MP4/MKV/AVI/WebM/disguised video/video MIME rejected; `purgeNonAudioSongs()` & v1→v4 migration verified |
| Folder browsing & blacklisting | `test/folder_blacklist_browser_test.dart` | Pass: `pickFolderDialog` navigation & selection, blacklist persistence, subdir exclusion, file-on-disk preservation, un-blacklist rescan without duplicates |
| Sayuri widget preview comparison | `test/widgets_preview_test.dart` | Pass: all 7 `SayuriWidgetSpec` styles render distinct layouts in `WidgetsPreviewPage` |
| Mini-player & player overlay navigation | `test/player_overlay_navigation_test.dart` | Pass (7/7): mini-player renders without `RenderFlex` overflow and navigation/gesture checks pass |

## Device-Only / Hardware Verification Matrix (Pending Physical Device)

The following categories are implemented and compiled into the Android debug APK, but **cannot be executed on this Linux host** because no physical Android device or emulator is connected:

- **Android notification artwork** (playing, track change, minimized, restored, missing/corrupt art) — *Pending physical Android device*
- **Lock-screen artwork** (Android 11–15 SystemUI media controls) — *Pending physical Android device*
- **Artwork retrieval & caching** (`content://` URIs, embedded JPEG/PNG, large/small covers on device) — *Pending physical Android device*
- **Artwork fallback** (missing/corrupt art fallback bitmap on device) — *Pending physical Android device*
- **OEM notification compatibility** (Pixel/AOSP, Samsung OneUI, Xiaomi MIUI/HyperOS, Oppo ColorOS) — *Untested on physical OEM ROMs*
- **Oto Music widget inventory & actual widget comparison** (Oto Music actual vs Sayuri actual vs Sayuri preview on launcher) — *Preview & XMLs aligned; launcher rendering pending device*
- **Widget playback controls** (Play, Pause, Previous, Next, Favorite, tap-to-open from home screen) — *Pending physical Android device*
- **Widget lifecycle** (minimized app, process recreation, device reboot via `BootReceiver`) — *Pending physical Android device*
- **Widget resizing & multiple-widget support** (multiple styles/sizes on home screen) — *Pending physical Android device*
- **Launcher compatibility** (Pixel Launcher, OneUI Home, Nova, Lawnchair) — *Untested on physical launchers*
- **Android SAF `ACTION_OPEN_DOCUMENT_TREE`** (external/removable SD storage & revoked permissions) — *Compiled; pending physical Android device*
- **Android system media volume (`AudioManager.STREAM_MUSIC`)** (in-app slider ↔ hardware volume button sync) — *Compiled; pending physical Android device*
