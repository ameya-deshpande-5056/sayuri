# Sayuri: goals and acceptance criteria

## Vision

A local-first music player that behaves like Oto Music — including the features
Oto sells as premium — on Android, iOS, Linux, Windows and macOS, without streaming,
accounts or lock-in. The library belongs to the listener; Sayuri reads it,
plays it and writes back to it safely.

## Target user

Someone with a large local library (FLAC/ALAC/hi-res, surround rips, rare
formats such as APE/WavPack/DSD) who wants a modern Material You player and
does not want a cloud service between them and their files.

## Success measures

1. Both reference libraries play end to end on this machine:
   `/home/ameya/Music/Ado - UTAS SONGS ONE PIECE FILM RED` and
   `/home/ameya/Music/Prime Time Golden Hour Show (Soundtrack) - Single`.
   Current result: 9/9 songs scan, decode and play (8× E-AC-3 5.1 768 kb/s
   “Dolby Digital Plus + Dolby Atmos” and 1× ALAC), verified by
   `integration_test/playback_test.dart`.
2. Every listed premium feature has a working implementation, a test where one can
   run on this host, and an honest device status.
3. A single player drives every surface: speaker, headphones, Bluetooth,
   notification, lock screen, Android Auto, Wear OS, home-screen widget and
   Chromecast.

## Acceptance criteria

### Library

- [x] Scan multiple folders, rescan incrementally, show progress.
- [x] Read tags and embedded artwork (ID3v1/v2, FLAC, Ogg/Opus, RIFF).
- [x] Browse songs, albums, artists, genres, folders and playlists.
- [x] Smart playlists (favourites, most played, recently played, recently
  added).
- [x] Search across the library.
- [x] Configurable artist/genre delimiters and excluded folders.

### Playback

- [x] Queue with repeat off/all/one and shuffle off/songs.
- [x] Gapless playback by preparing the next decoder.
- [x] True dual-deck crossfade with equal-power curves.
- [x] Sleep timer with fade-out and finish-track.
- [x] Speed and pitch without editing files.
- [x] ReplayGain off/track/album with preamp.
- [x] Pause on audio duck.
- [x] Universal decoder for every FFmpeg-supported format, with fallback to the
  platform decoder and a visible explanation when a native-looking file cannot
  be opened by it.

### Audio processing

- [x] 10/16/32-band graphic EQ, presets, bass boost, virtualizer.
- [x] EQ applied inside the decoder's audio-filter chain, not just in the UI.
- [x] AutoEq parametric-profile import, built-in neutral catalogue, per-device
  profile persistence.

### Lyrics and tags

- [x] Synced `.lrc` parsing, sidecar storage, embedded lyrics.
- [x] Online lyrics lookup (LRCLIB, NetEase, Kugou) and in-app lyrics editor.
- [x] Metadata/artwork lookup (iTunes, Deezer, MusicBrainz, Cover Art Archive,
  optional Last.fm).
- [x] Tag writing for MP3 (ID3v2), FLAC and Ogg/Opus, including artwork.
- [x] Batch tag editor.

### Statistics

- [x] Total time, plays, top songs/albums/artists, heatmap, busiest day,
  averages and streak.

### Customisation

- [x] Light/dark/system, dynamic colour, AMOLED black, accent presets.
- [x] Eleven now-playing themes.
- [x] Configurable grid, bottom navigation, home rows and pinned shortcuts.

### Backup

- [x] Versioned JSON backup/restore (settings, playlists, favourites, pins,
  play history).
- [x] Manual backup/restore from the app.
- [x] Scheduled backup wired to Android WorkManager and a desktop timer.

### System integration

- [x] Android MediaSession, media notification and media buttons.
- [x] Android Auto and Wear OS browsable `MediaBrowserService`.
- [x] Home-screen now-playing widget.
- [x] Chromecast discovery, connect, local-file streaming and transport
  controls.

### Responsive & multi-form-factor UI

- [x] Landscape two-pane layouts for Now Playing (all themes: art left, controls/bottom bar right) and Album/Artist detail screens.
- [x] Tablet (`>= 600dp` shortest width) responsive layout scaling (`NavigationRail` and adaptive grid columns).

### Desktop

- [x] Android, iOS, Linux, Windows and macOS targets generated with titles, sizes, install
  rules and icons.
- [x] Linux bundle builds on this host.

## Out of scope

- Streaming catalogues, social feeds, cloud sync, accounts and subscriptions.
- Copying Oto Music's proprietary assets, code or measured EQ databases.
- Editing audio files beyond tag/artwork writes.

## Open questions for the owner

- Which licence should the repository carry? (No `LICENSE` file exists yet.)
- Should release builds be signed with a real keystore before distribution?
- Which exact set of store listings is targeted (Play Store only, or also macOS
  App Store)? Store PNGs are generated for both.
