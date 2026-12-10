# Sayuri → Oto Music 5.1.8 Recon & Discrepancy Map

Reference sources:
- Decompiled Oto Music 5.1.8 (`com.piyush.music`, `versionCode 280050108`): `/home/ameya/oto-music-decompiled`
- Flutter UI Reimplementation: `/home/ameya/oto-music-plus-ui-flutter-reimplementation`
- Target codebase: `/home/ameya/sayuri`

## 1. Screen Inventory (Oto Music 5.1.8 vs Sayuri)

| ID | Screen | Oto Reference | Sayuri Location | Status | Key Discrepancies |
| --- | --- | --- | --- | --- | --- |
| S01 | App Shell & Bottom Nav | `MainActivity` (`layout/a2`), `MainFragment` (`layout/c0`), `OtoBottomNavigationView` | `lib/features/shell/presentation/library_shell.dart` | Partial | Dead `_SearchOverlay` code; Selection mode only wired in SongsPage, lacks Delete, clears poorly, "Select all" ignores current context. |
| S02 | Navigation Drawer | `C0852e`, `layout/ij`, `layout/eo` | `SayuriDrawer` in `library_shell.dart` | Partial | Missing hero now-playing header (`layout/eo`: artist bg, scrims, 56dp art, title/subtitle), missing counts on Library/Folders/Playing queue, missing Playing queue & Scan media entries, missing 360dp clamped width & 28dp right-corner radius (`lo`). |
| S03 | Home Screen | `HomeFragment`, `HomeItems` | `lib/features/home/presentation/home_page.dart` | Partial | Good row coverage; check quick actions and visual fidelity against `tokens.json`. |
| S04 | Songs List | `SongsListFragment`, `SongAdapter` | `lib/features/songs/presentation/songs_page.dart` | Complete/Partial | Multi-select works here; verify tile layout, selection checkmark overlay, fast scroller. |
| S05 | Albums List | `AlbumsListFragment`, `R.menu.e` | `lib/features/albums/presentation/albums_page.dart` | Partial | Missing long-press / overflow (`⋮`) context menu on album cards and list tiles; no album multi-selection. |
| S06 | Artists List | `ArtistsListFragment` | `lib/features/artists/presentation/artists_page.dart` | Partial | Missing long-press / overflow (`⋮`) context menu on artist cards and list tiles; missing grid count toggle on Artists page. |
| S07 | Genres & Folders | `GenresFragment`, `FoldersFragment` (`R.menu.d`) | `genres_page.dart`, `folders_page.dart` | Partial | Genres lack context menu (`MediaItemMenuDialog` `f13543a`). |
| S08 | Playlists | `PlaylistsFragment`, `R.menu.j` | `playlists_page.dart`, `playlist_detail_page.dart` | Partial | PlaylistDetail lacks multi-select CAB (`R.menu.h`: remove from playlist, delete, etc.). |
| S09 | Album Detail | `AlbumDetailFragment`, `R.menu.b` | `lib/features/albums/presentation/album_detail_page.dart` | Partial | Missing album overflow menu (Play next, Add to queue, Add to playlist, Edit album tags, Blacklist album, Share, Delete from device); no multi-select on tracklist. |
| S10 | Artist Detail | `ArtistDetailFragment` | `lib/features/artists/presentation/artist_detail_page.dart` | Partial | Missing artist overflow menu (Play next, Add to queue, Add to playlist, Share, Delete from device); no multi-select on tracklist. |
| S11 | Mini-Player | `MiniPlayerFragment`, `PlayerSheet` | `mini_player.dart`, `sliding_player_overlay.dart` | Complete/Partial | Check gesture & visual fidelity. |
| S12 | Now Playing | `MainPlayerFragment`, 10+ themes | `player_sheet.dart`, `now_playing_themes.dart` | Complete/Partial | 14 themes implemented; verify toolbar, lyrics, favorite sync. |
| S13 | Queue Sheet | `QueueSheet` (`layout/ca`) | `queue_sheet.dart` | Complete | Reorderable, save as playlist, jump to current. |
| S14 | Lyrics & Editor | `AnimatedLyricsView`, `EditLyricsFragment` | `karaoke_line.dart`, `lyrics_editor_page.dart` | Complete | Synced, karaoke, TTML, editor. |
| S15 | Equalizer & AutoEq | `EqualizerFragment` | `equalizer_page.dart`, `autoeq_page.dart` | Complete | 10/16/32 bands, AutoEq, bass/virtualizer/limiter. |
| S16 | Listening Stats | `ListeningStatsFragment` | `stats_page.dart` | Complete | Heatmap, rings, segmented control. |
| S17 | Sleep Timer | `SleepTimerDialView` | `sleep_timer_dial.dart` | Complete | 248x248 dial, -5/+5 pills, finish track. |
| S18 | Tag Editor | `TagEditorFragment` (`C6392` Song, `C6393` Album) | `tag_editor_page.dart` | Partial | Album-level tag editing not exposed from Album menus; batch mode lacks `ReleaseType` and `Composer` fields, and `TagEditorPage` uses `songs=` instead of dedicated album mode (`C6393` hides Title/Artist/Track/Disc/Composer, edits Album/AlbumArtist/Genre/Year/ReleaseType/Artwork). |
| S19 | Settings Main | `SettingsMainFragment` (`layout/c1`) | `settings_page.dart` | Partial | Sayuri has 7 flat sections (`Appearance`, `Playback`, `Library`, `Lyrics`, `Tags`, `Backup`, `About`) instead of Oto's 4 grouped categories (`Look & feel`: Themes & Colors, Now playing, Customization; `Content`: Library, Playlists, Images; `Playback`: Audio; `App`: Backup & restore, About). |
| S20 | Sub-Settings | `SubSettingParentFragment` (`layout/cd`), `ThemeFragment` | `SettingsSectionPage` in `settings_page.dart` | Partial | Settings split differently; some Oto settings missing or differently structured (e.g., `Customization` sub-screen, `Images` sub-screen, `Playlists` sub-screen, `PreampDialog` dual seekbars `-15..+15 dB` in `0.2 dB` steps). |
| S21 | Context Menus & Dialogs | `MediaItemMenuDialog` (`layout/b6`), `SortDialog`, `SelectGridCountDialog`, `BlacklistDialog`, `PreampDialog` | `SongMenuSheet`, inline dialogs | Partial | Missing `AlbumMenuSheet`, `ArtistMenuSheet`, `GenreMenuSheet`; `SortDialog` lacks direction switch inside sheet; `BlacklistDialog` lacks unified Filters sheet. |
