# Recon map: Oto Music+ (Cross-platform Flutter — Android, Linux, Windows, iOS, macOS)

Scope: Clean-room UI, tactile finger-flow, and feature parity for **Oto Music+** on top of Sayuri's existing real audio engine (`media_kit`/libmpv + FFmpeg), Drift/SQLite library, tag I/O, lyrics clients, stats, backup, Cast, and native widget/MediaSession bridges.
For: Sayuri (`/home/ameya/sayuri`) — an open-source, cross-platform clean-room music player.
Date: 2026-12-07

## Sources

| # | source | URL / path | notes |
| --- | --- | --- | --- |
| 1 | Clean-room Flutter UI/UX reference | `/home/ameya/oto-music-plus-ui-flutter-reimplementation/README.md` | Screen inventory, 8 Now Playing themes, 7 widgets, finger-flow specs |
| 2 | Clean-room gesture & overlay spec | `/home/ameya/oto-music-plus-ui-flutter-reimplementation/docs/UI_AND_GESTURE_ARCHITECTURE.md` | `SlidingPlayerOverlay` 3-way gestures, `OtoFastScroller`, `EqualizerScreen` knobs, `MainShell` |
| 3 | Clean-room Flutter reference code | `/home/ameya/oto-music-plus-ui-flutter-reimplementation/lib/` | Visual layouts, component structure, theme tokens, widget preview UI |
| 4 | Sayuri workspace & docs | `/home/ameya/sayuri/docs/STATUS.md`, `docs/OTO_GAP_LIST.md` | Existing real audio, Drift DB, tag/lyrics/Cast/widget backend |
| 5 | Public Oto Music Play Store listing | https://play.google.com/store/apps/details?id=com.piyush.music | Public feature list (EQ, lyrics, gapless, crossfade, widgets, Auto/Cast) |

## Core loop

Point the player at your local music folders, browse/search your library, and control continuous playback with tactile finger-flow (morphing mini-player, swipeable artwork, live synced lyrics, queue, and audio effects) across mobile and desktop.

## Screens

| ID | screen | route / how to reach | purpose | key components | states seen |
| --- | --- | --- | --- | --- | --- |
| S01 | Main Shell & Navigation | `/` (`/home` root shell) | Top search pill / app bar, drawer, 5-tab bottom nav, persistent mini-player | `NavigationBar` (`68 px`), Search Pill (`50 px`) or AppBar, `SayuriDrawer`, `SlidingPlayerOverlay` | default, searching, multi-select, drawer open, mini-player visible/dismissed |
| S02 | Home | `/home` (Tab 0) | Quick actions + personalized recommendation carousels & pinned items | Quick-action circles (History, Last added, Most played, Shuffle), horizontal carousels, `HomeArtistSection`, `HomeShortcutSection` | empty library, loading, filled, error |
| S03 | Albums | `/albums` (Tab 1) | Browse albums in configurable 1/2/3-column grid or list | Sort bar, grid density toggle, `OtoFastScroller` (A–Z bubble), album cards | empty, loading, filled, error |
| S04 | Album Detail | `/album?name=&artist=` | Album header, cover, Play/Shuffle/Pin actions, tracklist | `DetailHeader`, tracklist with `SongTile`, context menu | loading, filled, error |
| S05 | Songs | `/songs` (Tab 2) | Full track list with sorting, multi-select, and A–Z fast scroller | Sort menu (`SortSheet`), shuffle-all, `OtoFastScroller`, `SongTile` (playing EQ indicator, explicit `E` badge), multi-select bar | empty, loading, filled, multi-select, error |
| S06 | Playlists | `/playlists` (Tab 3) | Smart playlists (2-col grid) + user playlists + M3U/PLS import/export | Smart playlist cards (Favorites, Recently added, Most played, History), user playlist tiles, create/import actions | empty, loading, filled, error |
| S07 | Playlist Detail | `/playlist?id=&smart=` | Playlist tracks, Play/Shuffle/Pin, reorder/remove, export | `DetailHeader`, reorderable/removable `SongTile` list | empty, loading, filled, error |
| S08 | Artists | `/artists` (Tab 4) | Browse artists in configurable 1/2/3-column grid or list | Sort menu, grid density, `OtoFastScroller`, circular/card artist tiles | empty, loading, filled, error |
| S09 | Artist Detail | `/artist?name=` | Artist portrait, bio (Last.fm/iTunes/Wikipedia), albums, songs | `DetailHeader` with expandable bio, horizontal album row, song list | loading, filled (with/without bio), error |
| S10 | Genres | `/genres` (Drawer / Tab) | Color-coded genre cards or tiles with track counts | Color-coded genre cards/tiles, sort menu | empty, loading, filled, error |
| S11 | Genre Detail | `/genre?name=` | Songs & albums belonging to a genre | `DetailHeader`, Play/Shuffle, `SongTile` list | loading, filled, error |
| S12 | Folders | `/folders` (Drawer / Tab) | Folder tree browser, rescan trigger, blacklist/exclude support | Scan status card, folder tree tiles, blacklist/exclude toggle | empty, scanning, filled, error |
| S13 | Folder Browser | `/folder?path=` | Subfolders and audio files inside a directory | Breadcrumb/header, subfolders, `SongTile` list | empty, filled |
| S14 | Unified Search | Search pill tap / `/search` | Live-filtered search across Songs, Albums, Artists, Playlists | Auto-focused search field, category filter chips (`All`, `Songs`, `Albums`, `Artists`), grouped results | empty query, no results, filtered results |
| S15 | Sliding Mini-Player & Now Playing | Global `Overlay` (`SlidingPlayerOverlay`) | Persistent 62 px mini-player morphing 1:1 into full-screen Now Playing | 3-way gestures (up=expand, down=dismiss, L/R=skip), `ClipRect`+`OverflowBox`, 8+ `NowPlayingTheme`s, bidirectional artwork `PageView`, seekbar + audio info telemetry, volume slider, 5-icon action bar, inline synced lyrics | collapsed, dragging, expanded, inline-lyrics, dismissed, buffering |
| S16 | Queue (Up Next) | Now Playing → Queue | View, jump to, drag-to-reorder, and swipe-to-dismiss queue tracks | `ReorderableListView`, `Dismissible`, `+N` relative badge, active track border, clear/save-as-playlist | empty, filled, dragging |
| S17 | Lyrics Viewer & Editor | Now Playing → Lyrics / `/lyrics-editor` | Full-screen synced/plain/karaoke lyrics with tap-to-seek & LRC editor | `KaraokeLine` / synced auto-scroll, online fetch (LRCLIB/NetEase/Kugou), query override, LRC text/timestamp editor | instrumental/empty, plain, synced, karaoke, editing |
| S18 | Equalizer & AutoEq | Drawer / Now Playing → Equalizer (`/equalizer`, `/autoeq`) | 5/10/16/32-band EQ, presets, AutoEq profiles, Bass/Surround knobs | Vertical band sliders (`CapsuleSliderThumbShape`), preset chips, dual-axis `RotaryKnob` (Bass boost & Surround), AutoEq picker | disabled, enabled, custom, preset, AutoEq active |
| S19 | Sleep Timer | Now Playing / Drawer → Sleep | Countdown presets, custom minutes, or end-of-song stop | Preset chips, custom duration picker, end-of-track toggle, active countdown display | inactive, countdown active, end-of-song active |
| S20 | Tag Editor | Song menu / Multi-select → Tag editor (`/tag-editor`) | Single & batch ID3/Vorbis/MP4 tag editing + online/local cover art | Metadata form fields, online lookup (iTunes/MusicBrainz), local image picker, save/write | loading, editing, batch editing, saving, error |
| S21 | Listening Stats | Drawer → Stats (`/stats`) | Play counts, listening time, streaks, heatmap, top songs/albums/artists | Range selector pills, stat rings, activity heatmap, top lists | empty, filled |
| S22 | Settings & Sub-pages | Drawer → Settings (`/settings`, `/theme-editor`, `/shortcut-categories`, `/backup`, `/changelog`, `/about`) | Searchable settings, Theme Editor, Shortcut Categories, Home Screen Widget Previews, Backup/Restore, Changelog | Settings search, `ThemeEditorPage`, `ShortcutCategoriesPage`, `WidgetsPreviewScreen` (Android pin + cross-platform preview), `BackupPage` | default, searching, sub-section |
| S23 | Bottom Sheets & Dialogs | Contextual triggers | Media item actions, sort options, Cast device picker, multi-select batch bar | `MediaItemMenu`, `SortSheet`, `CastSheet`, multi-select `SelectionBar` | closed, open, scanning/connecting |

## Flows

```text
F01 Browse -> Play -> Morph to Now Playing (Finger-Flow)
    S01/S05 tap SongTile -> MiniPlayer appears -> Drag up (>8% or vy<-200) -> S15 Now Playing expanded
    happy path clicks: 1 tap + 1 drag
    edge: drag down on collapsed MiniPlayer dismisses & stops; swipe L/R skips track with parallax; keyboard/modal obscures MiniPlayer

F02 Swipe Artwork & Toggle Inline Synced Lyrics
    S15 Now Playing -> Swipe artwork PageView L/R -> Tap Lyrics icon -> Tap synced line to seek
    happy path clicks: 2 taps + 1 swipe
    edge: no lyrics found (offer online search / query override / editor); karaoke word timings

F03 Rapid Library Jump with A-Z Fast Scroller
    S05 Songs (or S03/S08/S06) -> Drag OtoFastScroller thumb -> Release at letter
    happy path clicks: 1 drag
    edge: empty list or short list (<1 viewport) hides scroller; non-alpha characters map to '#'

F04 Multi-Select Batch Action
    S05 Long-press SongTile -> Tap additional songs / Select All -> Add to playlist / Play next / Edit tags
    happy path clicks: 1 long-press + 2 taps
    edge: system back clears selection before leaving tab

F05 Queue Reorder & Swipe-to-Dismiss
    S15 Tap Queue -> Drag handle to reorder -> Swipe row left to remove -> Tap track to jump
    happy path clicks: 1 tap + 1 drag + 1 swipe
    edge: removing currently playing track advances cleanly; empty queue state

F06 Equalizer & Rotary Bass/Surround Adjustment
    S18 Equalizer -> Toggle on -> Select 5/10/16/32 bands or Preset -> Drag Bass/Surround RotaryKnob
    happy path clicks: 2 taps + 1 drag
    edge: system engine shows compatibility note; reset restores flat + 0 knobs

F07 Unified Search & Filter
    S01 Tap Search Pill -> Type query -> Tap filter chip (Songs/Albums/Artists) -> Tap result
    happy path clicks: 2 taps + typing
    edge: empty query shows recent/prompt; no matches empty state

F08 Home Screen Widget Preview & Pinning (Android / Cross-platform)
    S22 Settings -> Home screen widgets -> Inspect 7 widget previews -> Tap Pin to Home (Android API 26+)
    happy path clicks: 3 taps
    edge: desktop/iOS shows live previews with graceful "Android launcher pinning only" notice

F09 Edit Tags & Embedded Cover Art
    S05 Song menu -> Edit tags -> Fetch online metadata or pick local cover -> Save
    happy path clicks: 4 taps
    edge: read-only/scoped storage error surfaced clearly

F10 Configure Theme & Now Playing Style
    S22 Settings -> Theme editor -> Pick mode (System/Light/Dark/AMOLED), accent, NowPlayingTheme -> Live preview
    happy path clicks: 3 taps
    edge: contrast ratio preserved across light/dark/AMOLED
```

## Components

| component | variants | states | used on |
| --- | --- | --- | --- |
| `SlidingPlayerOverlay` | collapsed (62 px), expanded (full-screen) | idle, dragging-up, dragging-down-dismiss, dragging-horizontal, obscured-by-modal | Global `Overlay` above `Navigator` (S01–S23) |
| `OtoFastScroller` | A–Z thumb pill + teardrop badge | hidden, idle, dragging (widened + bubble) | S03, S05, S06, S08 |
| `RotaryKnob` | 270° arc painter (Bass boost, Surround) | disabled, idle, dragging (vertical + horizontal) | S18 |
| `SongTile` | standard, queue (+N badge), multi-select | default, playing (EQ indicator), selected, explicit `E` | S04, S05, S07, S09, S11, S13, S14, S16 |
| `ArtworkImage` | square, rounded, circular, hero | placeholder/initials, loaded, error fallback | S01–S17, S20, S22 |
| `MediaItemMenu` | song, album, artist, playlist | open, closed | S02–S14 |
| `SortSheet` | songs, albums, artists, genres, folders, playlists | asc, desc, selected criterion | S03, S05, S06, S08, S10, S12 |
| `CastSheet` | device list, connected controls | scanning, empty, connecting, connected | S01, S15 |
| `SleepTimerDialog` | presets, custom, end-of-song | inactive, countdown, end-of-song | S01, S15 |
| `SearchPillBar` | 50 px pill (drawer + search + cast) | idle, active | S01 |

## Inferred data model

```text
Song          id, path, title, artist, album, albumArtist, genre, year, trackNumber, discNumber,
              durationMs, artworkPath, playCount, dateAdded, isFavorite, isExplicit, bitrate, sampleRate, codec
              evidence: Sayuri `Song` model + Drift `songs` table + Oto `SongTile`/`NowPlayingScreen`
              confidence: high

Album         name, artist, artworkPath, songCount, year, songs
              evidence: Sayuri `Album` + S03/S04
              confidence: high

Artist        name, artworkPath, bio, albumCount, songCount
              evidence: Sayuri `Artist` + `ArtistInfo` + S08/S09
              confidence: high

Playlist      id, name, isSmart, smartKind, songIds, updatedAt, isPinned
              evidence: Sayuri `Playlist` + Drift `playlists` / `playlist_songs`
              confidence: high

QueueState    songs, currentIndex, shuffleMode, repeatMode, playbackSource
              evidence: Sayuri `QueueState` + `PlayerState`
              confidence: high

AppSettings   themeMode, amoled, dynamicColor, paletteHue, paletteVariant, paletteContrast,
              nowPlayingTheme, gridColumns, equalizerEnabled, equalizerBands, equalizerGains,
              equalizerPreset, bassBoost, virtualizer, autoEqProfileId, bottomNavItems,
              homeRows, shortcutCategories, sortPreferences, crossfadeMs, replayGainMode
              evidence: Sayuri `AppSettings` (SharedPreferences)
              confidence: high
```

Relationships: `Album 1-n Song`, `Artist n-n Song`, `Playlist n-n Song`, `Song 1-n ListeningEvent`, `QueueState 0-n Song`.

## Feature matrix

See `replica/features.csv` for the complete pre-scored breakdown (`yes` / `partial` / `no` / `skip`).

## Out of scope (cannot or should not be cloned)

- **Oto Music+ Play Billing paywall / donations**: Sayuri ships all features free and open-source (`skip`).
- **Proprietary Oto Music artwork, icons, or measured EQ data**: Replaced with clean-room Sayuri assets (`skip`).
- **Google's signed Android Auto allowlist (`a.xml`)**: Proprietary Google signature (`skip`).
- **Native C++ TagLib binary**: Sayuri uses pure Dart tag I/O + `media_kit`/libmpv (`skip`).

## Size

Screens: 23, Flows: 10, Entities: 6.
Hard parts (remaining UI/gesture work):
1. Global `Overlay`-mounted `SlidingPlayerOverlay` with 3-way gestures + `ClipRect`/`OverflowBox` overflow-free morphing integrated cleanly with `go_router` + `LibraryShell` + `PlayerController`.
2. `NowPlayingScreen` bidirectional `PageView` + inline synced lyrics + telemetry + volume slider + 5-icon action bar.
3. `OtoFastScroller` A–Z thumb + teardrop badge + `EqualizerPage` dual-axis `RotaryKnob` + `WidgetsPreviewScreen` with Android `requestPinWidget` bridge.

Size: **M** (core backend is already built; remaining work is focused UI/gesture/polish slices).
