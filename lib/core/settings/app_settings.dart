import 'package:flutter/material.dart';
import '../theme/color_presets.dart';
import 'shortcut_categories.dart';
import 'sort_options.dart';

enum PlaybackEngine { system, ffmpeg }
enum ReplayGainMode { off, track, album }

/// Oto's `CutOff` enum for "recently played" and "last added": Today, This
/// week, This month, Past three months, Past year.
enum LibraryCutOff {
  today('Today', 1),
  thisWeek('This week', 7),
  thisMonth('This month', 30),
  pastThreeMonths('Past three months', 90),
  pastYear('Past year', 365);

  const LibraryCutOff(this.label, this.days);

  final String label;
  final int days;

  static LibraryCutOff fromDays(int days) {
    if (days <= 1) return today;
    if (days <= 7) return thisWeek;
    if (days <= 30) return thisMonth;
    if (days <= 90) return pastThreeMonths;
    return pastYear;
  }
}

/// Oto's `MetadataDownloadOptions`: automatic metadata/artwork downloads are
/// Always, Only on Wi-Fi, or Never.
enum MetadataDownloadMode {
  always('Always'),
  onlyWifi('Only Wi-Fi'),
  never('Never');

  const MetadataDownloadMode(this.label);

  final String label;
}

/// Reverb presets applied in the decoder's filter chain (G47).
enum ReverbPreset {
  off('Off'),
  room('Room'),
  hall('Hall'),
  plate('Plate');

  const ReverbPreset(this.label);
  final String label;

  static ReverbPreset fromName(String? name) => values.firstWhere(
        (preset) => preset.name == name,
        orElse: () => ReverbPreset.off,
      );
}

/// Material You tonal-palette variants (G11).
///
/// These mirror Flutter's [DynamicSchemeVariant]; keeping the enum here means
/// the persisted settings never depend on a Flutter enum's declaration order.
enum PaletteVariant {
  tonalSpot('Tonal spot'),
  vibrant('Vibrant'),
  expressive('Expressive'),
  fidelity('Fidelity'),
  content('Content'),
  neutral('Neutral'),
  monochrome('Monochrome'),
  rainbow('Rainbow'),
  fruitSalad('Fruit salad');

  const PaletteVariant(this.label);
  final String label;
}

class DelimiterConfig {
  const DelimiterConfig({
    this.artists = ';/&,',
    this.genres = ';/&,',
    this.artistWords = const ['feat.', 'ft.'],
  });
  final String artists, genres;
  final List<String> artistWords;
  DelimiterConfig copyWith({
    String? artists,
    String? genres,
    List<String>? artistWords,
  }) =>
      DelimiterConfig(
        artists: artists ?? this.artists,
        genres: genres ?? this.genres,
        artistWords: artistWords ?? this.artistWords,
      );
  Map<String, Object?> toJson() => {
        'artists': artists,
        'genres': genres,
        'artistWords': artistWords,
      };
  factory DelimiterConfig.fromJson(Map<String, Object?> json) => DelimiterConfig(
        artists: json['artists'] as String? ?? ';/&,',
        genres: json['genres'] as String? ?? ';/&,',
        artistWords: json['artistWords'] is List
            ? (json['artistWords'] as List).whereType<String>().toList()
            : const ['feat.', 'ft.'],
      );
}

enum HomeRowKind {
  shortcuts('Shortcuts'), forYou('For you'), dailyMixes('Daily mixes'),
  recentSongs('Recent songs'), recentAlbums('Recent albums'),
  onRepeatSongs('On repeat songs'), onRepeatAlbums('On repeat albums'),
  onRepeatArtists('On repeat artists'),
  topSongs('Top songs'), topAlbums('Top albums'), topArtists('Top artists'),
  forgotten('Forgotten favourites'), hiddenGems('Hidden gems'),
  trendingSongs('Trending songs'), trendingAlbums('Trending albums'),
  trendingArtists('Trending artists'), mostPlayedSongs('Most played songs'),
  favorites('Favourites'), pinned('Pinned'), folders('Folders'),
  listeningStats('Listening stats'), smartPlaylists('Smart playlists'),
  artists('Artists'), forgottenAlbums('Forgotten albums'),
  forgottenArtists('Forgotten artists');
  const HomeRowKind(this.label);
  final String label;
}

class AppSettings {
  AppSettings({
    this.themeMode = ThemeMode.system,
    this.accentPreset = AccentPreset.hue,
    this.paletteHue,
    this.paletteVariant = PaletteVariant.tonalSpot,
    this.paletteContrast = 0.0,
    this.dynamicColor = true,
    this.amoled = false,
    this.edgeToEdge = true,
    this.bottomNavItems = const ['home', 'albums', 'songs', 'playlists', 'artists'],
    this.homeRows = const [
      HomeRowKind.shortcuts,
      HomeRowKind.forYou,
      HomeRowKind.pinned,
      HomeRowKind.dailyMixes,
      HomeRowKind.hiddenGems,
      HomeRowKind.onRepeatSongs,
      HomeRowKind.topSongs,
      HomeRowKind.forgotten,
      HomeRowKind.topAlbums,
      HomeRowKind.topArtists,
      HomeRowKind.recentSongs,
      HomeRowKind.recentAlbums,
      HomeRowKind.artists,
      HomeRowKind.favorites,
      HomeRowKind.listeningStats,
    ],
    this.gridCount = 2,
    this.engine = PlaybackEngine.ffmpeg,
    this.gapless = true,
    this.crossfadeMs = 0,
    this.replayGainMode = ReplayGainMode.off,
    this.preampDb = 0.0,
    this.pauseOnDuck = true,
    this.speed = 1.0,
    this.pitch = 1.0,
    this.sleepTimerFadeOut = true,
    this.finishTrackOnSleep = false,
    this.fadeDurationMs = 150,
    this.lyricsFontScale = 1.0,
    this.lyricsAlignment = 'center',
    this.nowPlayingTheme = 'default',
    this.showVolumeSlider = false,
    this.showSongInfo = true,
    this.showSeeAllButton = true,
    this.equalizerBands = 10,
    this.equalizerEnabled = false,
    this.equalizerPreset = 'flat',
    List<double>? equalizerGains,
    this.bassBoost = 0.0,
    this.virtualizer = 0.0,
    this.autoEqProfileId,
    this.delimiters = const DelimiterConfig(),
    this.multipleArtistsSupport = true,
    this.multipleGenresSupport = true,
    this.alwaysNavigateToFirstArtist = false,
    this.scanFolders = const [],
    this.excludedFolders = const [],
    this.backupInterval = 'off',
    this.backupFolder,
    this.showScanProgress = true,
    this.lastBackupAt,
    this.metadataProviders = const ['itunes','deezer','musicbrainz','coverart'],
    this.lyricsProviders = const ['lrclib', 'netease', 'kugou'],
    this.lastfmApiKey = '',
    this.onlineLyricsEnabled = true,
    this.localeCode = '',
    this.lockPitchToSpeed = false,
    this.replayGainPreampMissingDb = 0.0,
    this.volumeBoostDb = 0.0,
    this.reverbPreset = ReverbPreset.off,
    this.keepShuffle = false,
    this.autoPlayOnHeadset = false,
    this.miniPlayerExtraControls = false,
    this.lockscreenArtwork = true,
    this.lockscreenBlur = false,
    this.minDurationMs = 0,
    this.maxDurationMs = 0,
    this.includeSingles = true,
    this.recentlyAddedCutoff = LibraryCutOff.thisMonth,
    this.recentlyPlayedCutoff = LibraryCutOff.thisMonth,
    this.playlistExportPath,
    this.metadataDownloadMode = MetadataDownloadMode.always,
    this.useMediaStoreArtwork = true,
    this.cacheImages = true,
    this.crashReporting = false,
    this.shortcutCategories = defaultShortcutCategories,
    this.songsSort = SongsSort.title,
    this.albumSort = CollectionSort.name,
    this.artistSort = CollectionSort.name,
    this.genreSort = CollectionSort.name,
    this.folderSort = CollectionSort.name,
    this.playlistSort = PlaylistSort.recentlyUpdated,
  }) : equalizerGains = equalizerGains ?? List.filled(32, 0.0);

  final ThemeMode themeMode;
  final AccentPreset accentPreset;
  /// 0–359 for [AccentPreset.customHue]; null lets the preset's seed win.
  final int? paletteHue;
  final PaletteVariant paletteVariant;
  /// 0.0 standard, 0.5 medium, 1.0 high contrast.
  final double paletteContrast;
  final bool dynamicColor, amoled;
  final bool edgeToEdge;
  final List<String> bottomNavItems;
  final List<HomeRowKind> homeRows;
  final int gridCount;
  final PlaybackEngine engine;
  final bool gapless;
  final int crossfadeMs;
  final ReplayGainMode replayGainMode;
  final double preampDb;
  final bool pauseOnDuck;
  final double speed, pitch;
  final bool sleepTimerFadeOut, finishTrackOnSleep;
  final int fadeDurationMs;
  final double lyricsFontScale;
  final String lyricsAlignment;
  final String nowPlayingTheme;
  final bool showVolumeSlider;
  final bool showSongInfo;
  final bool showSeeAllButton;
  final int equalizerBands;
  final bool equalizerEnabled;
  final String equalizerPreset;
  final List<double> equalizerGains;
  final double bassBoost, virtualizer;
  final String? autoEqProfileId;
  final DelimiterConfig delimiters;
  final bool multipleArtistsSupport;
  final bool multipleGenresSupport;
  final bool alwaysNavigateToFirstArtist;
  final List<String> scanFolders, excludedFolders;
  final String backupInterval;
  final String? backupFolder;
  final DateTime? lastBackupAt;
  final bool showScanProgress;
  final List<String> metadataProviders;
  final List<String> lyricsProviders;
  final String lastfmApiKey;
  final bool onlineLyricsEnabled;

  /// Empty means "follow the system language" (G16).
  final String localeCode;

  /// Vinyl-style speed change: when on, the pitch follows the speed slider
  /// instead of staying independent (G41).
  final bool lockPitchToSpeed;

  /// Extra gain for tracks that carry no ReplayGain tag, so they can be
  /// matched to analysed tracks without touching the analysed ones (G41).
  final double replayGainPreampMissingDb;

  /// Look-ahead limited output gain in dB, 0 = off (G47).
  final double volumeBoostDb;
  final ReverbPreset reverbPreset;

  /// Keep the shuffle mode when a new queue starts (G40).
  final bool keepShuffle;

  /// Resume playback when a wired headset or Bluetooth audio device connects
  /// (G40; the decision is made on the Android side).
  final bool autoPlayOnHeadset;

  /// Show previous/next buttons in the collapsed mini-player (G39).
  final bool miniPlayerExtraControls;

  /// Whether the Android lock-screen/notification shows the cover and whether
  /// it is blurred (G39).
  final bool lockscreenArtwork;
  final bool lockscreenBlur;

  /// Library duration filter in milliseconds (G35); 0 disables that bound.
  final int minDurationMs;
  final int maxDurationMs;

  /// Show one-track albums in the album list / album artists (G36).
  final bool includeSingles;

  /// Windows used by the "Recently added" and "Recently played" smart
  /// playlists (G46). Oto stores these as its five `CutOff` values, not as an
  /// arbitrary number of days.
  final LibraryCutOff recentlyAddedCutoff;
  final LibraryCutOff recentlyPlayedCutoff;
  final String? playlistExportPath;

  /// When Oto fetches metadata/artwork automatically (G44). Oto's
  /// `MetadataDownloadOptions` has exactly these three values
  /// (`"always"`, `"only_wifi"`, `"never"`), so a plain on/off switch is not
  /// the same behaviour.
  final MetadataDownloadMode metadataDownloadMode;

  /// Prefer the artwork MediaStore already has for the album instead of the
  /// embedded/folder cover (G43). Oto exposes this as "Use MediaStore provided
  /// artworks" — faster, but it can show the wrong cover.
  final bool useMediaStoreArtwork;
  final bool cacheImages;

  /// True when automatic downloads are enabled in any form.
  bool get autoDownloadMetadata =>
      metadataDownloadMode != MetadataDownloadMode.never;

  /// Write crash diagnostics for the next launch (Oto's `crashReporting`).
  final bool crashReporting;

  /// Named home shortcut rows, drawn in this order (G14).
  final List<ShortcutCategory> shortcutCategories;

  /// Persisted list orders (G8), so a restart keeps the choice.
  final SongsSort songsSort;
  final CollectionSort albumSort, artistSort, genreSort, folderSort;
  final PlaylistSort playlistSort;

  bool get hasAmoled => amoled;

  AppSettings copyWith({
    ThemeMode? themeMode, AccentPreset? accentPreset,
    int? paletteHue, bool clearPaletteHue = false,
    PaletteVariant? paletteVariant, double? paletteContrast,
    bool? dynamicColor, bool? amoled,
    bool? edgeToEdge, List<String>? bottomNavItems, List<HomeRowKind>? homeRows,
    int? gridCount, PlaybackEngine? engine, bool? gapless, int? crossfadeMs,
    ReplayGainMode? replayGainMode, double? preampDb, bool? pauseOnDuck,
    double? speed, double? pitch, bool? sleepTimerFadeOut, bool? finishTrackOnSleep,
    int? fadeDurationMs, double? lyricsFontScale, String? lyricsAlignment,
    String? nowPlayingTheme, bool? showVolumeSlider, bool? showSongInfo, bool? showSeeAllButton, int? equalizerBands, bool? equalizerEnabled,
    String? equalizerPreset, List<double>? equalizerGains,
    double? bassBoost, double? virtualizer,     String? autoEqProfileId,
    bool clearAutoEqProfile = false,
    DelimiterConfig? delimiters, bool? multipleArtistsSupport, bool? multipleGenresSupport, bool? alwaysNavigateToFirstArtist, List<String>? scanFolders, List<String>? excludedFolders,
    String? backupInterval, String? backupFolder, bool clearBackupFolder = false,
    DateTime? lastBackupAt, bool? showScanProgress,
    List<String>? metadataProviders, List<String>? lyricsProviders, String? lastfmApiKey, bool? onlineLyricsEnabled,
    String? localeCode, bool? lockPitchToSpeed, double? replayGainPreampMissingDb,
    double? volumeBoostDb, ReverbPreset? reverbPreset, bool? keepShuffle,
    bool? autoPlayOnHeadset, bool? miniPlayerExtraControls,
    bool? lockscreenArtwork, bool? lockscreenBlur,
    int? minDurationMs, int? maxDurationMs, bool? includeSingles,
    LibraryCutOff? recentlyAddedCutoff, LibraryCutOff? recentlyPlayedCutoff,
    String? playlistExportPath, bool clearPlaylistExportPath = false,
    MetadataDownloadMode? metadataDownloadMode, bool? useMediaStoreArtwork,
    bool? cacheImages,
    bool? crashReporting,
    List<ShortcutCategory>? shortcutCategories,
    SongsSort? songsSort, CollectionSort? albumSort, CollectionSort? artistSort,
    CollectionSort? genreSort, CollectionSort? folderSort, PlaylistSort? playlistSort,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode, accentPreset: accentPreset ?? this.accentPreset,
        paletteHue: clearPaletteHue ? null : (paletteHue ?? this.paletteHue),
        paletteVariant: paletteVariant ?? this.paletteVariant,
        paletteContrast: paletteContrast ?? this.paletteContrast,
        dynamicColor: dynamicColor ?? this.dynamicColor, amoled: amoled ?? this.amoled,
        edgeToEdge: edgeToEdge ?? this.edgeToEdge,
        bottomNavItems: bottomNavItems ?? this.bottomNavItems,
        homeRows: homeRows ?? this.homeRows, gridCount: gridCount ?? this.gridCount,
        engine: engine ?? this.engine, gapless: gapless ?? this.gapless,
        crossfadeMs: crossfadeMs ?? this.crossfadeMs, replayGainMode: replayGainMode ?? this.replayGainMode,
        preampDb: preampDb ?? this.preampDb, pauseOnDuck: pauseOnDuck ?? this.pauseOnDuck,
        speed: speed ?? this.speed, pitch: pitch ?? this.pitch,
        sleepTimerFadeOut: sleepTimerFadeOut ?? this.sleepTimerFadeOut,
        finishTrackOnSleep: finishTrackOnSleep ?? this.finishTrackOnSleep,
        fadeDurationMs: fadeDurationMs ?? this.fadeDurationMs,
        lyricsFontScale: lyricsFontScale ?? this.lyricsFontScale,
        lyricsAlignment: lyricsAlignment ?? this.lyricsAlignment,
        nowPlayingTheme: nowPlayingTheme ?? this.nowPlayingTheme,
        showVolumeSlider: showVolumeSlider ?? this.showVolumeSlider,
        showSongInfo: showSongInfo ?? this.showSongInfo,
        showSeeAllButton: showSeeAllButton ?? this.showSeeAllButton,
        equalizerBands: equalizerBands ?? this.equalizerBands,
        equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
        equalizerPreset: equalizerPreset ?? this.equalizerPreset,
        equalizerGains: equalizerGains ?? this.equalizerGains,
        bassBoost: bassBoost ?? this.bassBoost, virtualizer: virtualizer ?? this.virtualizer,
        autoEqProfileId: clearAutoEqProfile ? null : (autoEqProfileId ?? this.autoEqProfileId),
        delimiters: delimiters ?? this.delimiters,
        multipleArtistsSupport:
            multipleArtistsSupport ?? this.multipleArtistsSupport,
        multipleGenresSupport:
            multipleGenresSupport ?? this.multipleGenresSupport,
        alwaysNavigateToFirstArtist:
            alwaysNavigateToFirstArtist ?? this.alwaysNavigateToFirstArtist,
        scanFolders: scanFolders ?? this.scanFolders,
        excludedFolders: excludedFolders ?? this.excludedFolders,
        backupInterval: backupInterval ?? this.backupInterval,
        backupFolder: clearBackupFolder
            ? null
            : (backupFolder ?? this.backupFolder),
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        showScanProgress: showScanProgress ?? this.showScanProgress,
        metadataProviders: metadataProviders ?? this.metadataProviders,
        lyricsProviders: lyricsProviders ?? this.lyricsProviders,
        lastfmApiKey: lastfmApiKey ?? this.lastfmApiKey,
        onlineLyricsEnabled: onlineLyricsEnabled ?? this.onlineLyricsEnabled,
        localeCode: localeCode ?? this.localeCode,
        lockPitchToSpeed: lockPitchToSpeed ?? this.lockPitchToSpeed,
        replayGainPreampMissingDb:
            replayGainPreampMissingDb ?? this.replayGainPreampMissingDb,
        volumeBoostDb: volumeBoostDb ?? this.volumeBoostDb,
        reverbPreset: reverbPreset ?? this.reverbPreset,
        keepShuffle: keepShuffle ?? this.keepShuffle,
        autoPlayOnHeadset: autoPlayOnHeadset ?? this.autoPlayOnHeadset,
        miniPlayerExtraControls:
            miniPlayerExtraControls ?? this.miniPlayerExtraControls,
        lockscreenArtwork: lockscreenArtwork ?? this.lockscreenArtwork,
        lockscreenBlur: lockscreenBlur ?? this.lockscreenBlur,
        minDurationMs: minDurationMs ?? this.minDurationMs,
        maxDurationMs: maxDurationMs ?? this.maxDurationMs,
        includeSingles: includeSingles ?? this.includeSingles,
        recentlyAddedCutoff:
            recentlyAddedCutoff ?? this.recentlyAddedCutoff,
        recentlyPlayedCutoff:
            recentlyPlayedCutoff ?? this.recentlyPlayedCutoff,
        playlistExportPath: clearPlaylistExportPath
            ? null
            : (playlistExportPath ?? this.playlistExportPath),
        metadataDownloadMode:
            metadataDownloadMode ?? this.metadataDownloadMode,
        useMediaStoreArtwork:
            useMediaStoreArtwork ?? this.useMediaStoreArtwork,
        cacheImages: cacheImages ?? this.cacheImages,
        crashReporting: crashReporting ?? this.crashReporting,
        shortcutCategories: shortcutCategories ?? this.shortcutCategories,
        songsSort: songsSort ?? this.songsSort,
        albumSort: albumSort ?? this.albumSort,
        artistSort: artistSort ?? this.artistSort,
        genreSort: genreSort ?? this.genreSort,
        folderSort: folderSort ?? this.folderSort,
        playlistSort: playlistSort ?? this.playlistSort,
      );

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name, 'accentPreset': accentPreset.name,
    'paletteHue': paletteHue, 'paletteVariant': paletteVariant.name,
    'paletteContrast': paletteContrast,
    'dynamicColor': dynamicColor, 'amoled': amoled, 'edgeToEdge': edgeToEdge,
    'bottomNavItems': bottomNavItems, 'homeRows': homeRows.map((e) => e.name).toList(),
    'gridCount': gridCount, 'engine': engine.name, 'gapless': gapless,
    'crossfadeMs': crossfadeMs, 'replayGainMode': replayGainMode.name,
    'preampDb': preampDb, 'pauseOnDuck': pauseOnDuck, 'speed': speed, 'pitch': pitch,
    'sleepTimerFadeOut': sleepTimerFadeOut, 'finishTrackOnSleep': finishTrackOnSleep,
    'fadeDurationMs': fadeDurationMs, 'lyricsFontScale': lyricsFontScale,
    'lyricsAlignment': lyricsAlignment, 'nowPlayingTheme': nowPlayingTheme,
    'showVolumeSlider': showVolumeSlider,
    'showSongInfo': showSongInfo,
    'showSeeAllButton': showSeeAllButton,
    'equalizerBands': equalizerBands, 'equalizerEnabled': equalizerEnabled,
    'equalizerPreset': equalizerPreset, 'equalizerGains': equalizerGains,
    'bassBoost': bassBoost, 'virtualizer': virtualizer, 'autoEqProfileId': autoEqProfileId,
    'delimiters': delimiters.toJson(),
    'multipleArtistsSupport': multipleArtistsSupport,
    'multipleGenresSupport': multipleGenresSupport,
    'alwaysNavigateToFirstArtist': alwaysNavigateToFirstArtist,
    'scanFolders': scanFolders,
    'excludedFolders': excludedFolders, 'backupInterval': backupInterval,
    'backupFolder': backupFolder,
    'lastBackupAt': lastBackupAt?.toIso8601String(), 'showScanProgress': showScanProgress,
    'metadataProviders': metadataProviders, 'lyricsProviders': lyricsProviders, 'lastfmApiKey': lastfmApiKey,
    'onlineLyricsEnabled': onlineLyricsEnabled,
    'localeCode': localeCode,
    'lockPitchToSpeed': lockPitchToSpeed,
    'replayGainPreampMissingDb': replayGainPreampMissingDb,
    'volumeBoostDb': volumeBoostDb,
    'reverbPreset': reverbPreset.name,
    'keepShuffle': keepShuffle,
    'autoPlayOnHeadset': autoPlayOnHeadset,
    'miniPlayerExtraControls': miniPlayerExtraControls,
    'lockscreenArtwork': lockscreenArtwork,
    'lockscreenBlur': lockscreenBlur,
    'minDurationMs': minDurationMs,
    'maxDurationMs': maxDurationMs,
    'includeSingles': includeSingles,
    'recentlyAddedCutoff': recentlyAddedCutoff.name,
    'recentlyPlayedCutoff': recentlyPlayedCutoff.name,
    'playlistExportPath': playlistExportPath,
    'metadataDownloadMode': metadataDownloadMode.name,
    'useMediaStoreArtwork': useMediaStoreArtwork,
    'cacheImages': cacheImages,
    'crashReporting': crashReporting,
    // Kept for backups made before the three-way mode existed.
    'autoDownloadMetadata': autoDownloadMetadata,
    'shortcutCategories': shortcutCategories.map((c) => c.toJson()).toList(),
    'songsSort': songsSort.name, 'albumSort': albumSort.name,
    'artistSort': artistSort.name, 'genreSort': genreSort.name,
    'folderSort': folderSort.name, 'playlistSort': playlistSort.name,
  };

  /// Reads a cut-off, upgrading the old free-form day count.
  static LibraryCutOff _cutoff(
    Map<String, Object?> json,
    String key,
    LibraryCutOff fallback,
  ) {
    final raw = json[key];
    if (raw is String) {
      for (final cutoff in LibraryCutOff.values) {
        if (cutoff.name == raw) return cutoff;
      }
    }
    final legacy = json[key.replaceFirst('Cutoff', 'Days')];
    if (legacy is int) return LibraryCutOff.fromDays(legacy);
    return fallback;
  }

  /// Reads the three-way mode, upgrading a backup that only stored the old
  /// `autoDownloadMetadata` switch (true meant Always).
  static MetadataDownloadMode _metadataMode(
    Map<String, Object?> json,
    AppSettings defaults,
  ) {
    final raw = json['metadataDownloadMode'];
    if (raw is String) {
      for (final mode in MetadataDownloadMode.values) {
        if (mode.name == raw) return mode;
      }
    }
    final legacy = json['autoDownloadMetadata'];
    if (legacy is bool) {
      return legacy ? MetadataDownloadMode.always : MetadataDownloadMode.never;
    }
    return defaults.metadataDownloadMode;
  }

  factory AppSettings.fromJson(Map<String, Object?> json) {
    T? pick<T>(String key) => json[key] is T ? json[key] as T : null;
    List<String> strs(String key) => (json[key] as List?)?.whereType<String>().toList() ?? const [];
    List<double> dbl(String key) => (json[key] as List?)?.whereType<num>().map((e) => e.toDouble()).toList() ?? const [];
    final d = AppSettings();
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere((e) => e.name == pick<String>('themeMode'), orElse: () => d.themeMode),
      accentPreset: AccentPreset.values.firstWhere((e) => e.name == pick<String>('accentPreset'), orElse: () => d.accentPreset),
      paletteHue: (pick<int>('paletteHue') ?? d.paletteHue)?.clamp(0, 359),
      paletteVariant: PaletteVariant.values.firstWhere((e) => e.name == pick<String>('paletteVariant'), orElse: () => d.paletteVariant),
      paletteContrast: (pick<num>('paletteContrast') ?? d.paletteContrast).toDouble().clamp(0.0, 1.0),
      dynamicColor: pick<bool>('dynamicColor') ?? d.dynamicColor,
      amoled: pick<bool>('amoled') ?? d.amoled,
      edgeToEdge: pick<bool>('edgeToEdge') ?? d.edgeToEdge,
      bottomNavItems: strs('bottomNavItems').isEmpty ? d.bottomNavItems : strs('bottomNavItems'),
      homeRows: strs('homeRows').isEmpty
          ? d.homeRows
          : [
              for (final name in strs('homeRows'))
                if (HomeRowKind.values.any((e) => e.name == name))
                  HomeRowKind.values.firstWhere((e) => e.name == name),
            ],
      gridCount: pick<int>('gridCount') ?? d.gridCount,
      engine: PlaybackEngine.values.firstWhere((e) => e.name == pick<String>('engine'), orElse: () => d.engine),
      gapless: pick<bool>('gapless') ?? d.gapless,
      crossfadeMs: pick<int>('crossfadeMs') ?? d.crossfadeMs,
      replayGainMode: ReplayGainMode.values.firstWhere((e) => e.name == pick<String>('replayGainMode'), orElse: () => d.replayGainMode),
      preampDb: (pick<num>('preampDb') ?? d.preampDb).toDouble(),
      pauseOnDuck: pick<bool>('pauseOnDuck') ?? d.pauseOnDuck,
      speed: (pick<num>('speed') ?? d.speed).toDouble(),
      pitch: (pick<num>('pitch') ?? d.pitch).toDouble(),
      sleepTimerFadeOut: pick<bool>('sleepTimerFadeOut') ?? d.sleepTimerFadeOut,
      finishTrackOnSleep: pick<bool>('finishTrackOnSleep') ?? d.finishTrackOnSleep,
      fadeDurationMs: pick<int>('fadeDurationMs') ?? d.fadeDurationMs,
      lyricsFontScale: (pick<num>('lyricsFontScale') ?? d.lyricsFontScale).toDouble(),
      lyricsAlignment: pick<String>('lyricsAlignment') ?? d.lyricsAlignment,
      nowPlayingTheme: pick<String>('nowPlayingTheme') ?? d.nowPlayingTheme,
      showVolumeSlider: pick<bool>('showVolumeSlider') ?? d.showVolumeSlider,
      showSongInfo: pick<bool>('showSongInfo') ?? d.showSongInfo,
      showSeeAllButton: pick<bool>('showSeeAllButton') ?? d.showSeeAllButton,
      equalizerBands: pick<int>('equalizerBands') ?? d.equalizerBands,
      equalizerEnabled: pick<bool>('equalizerEnabled') ?? d.equalizerEnabled,
      equalizerPreset: pick<String>('equalizerPreset') ?? d.equalizerPreset,
      equalizerGains: dbl('equalizerGains').length == 32 ? dbl('equalizerGains') : d.equalizerGains,
      bassBoost: (pick<num>('bassBoost') ?? d.bassBoost).toDouble(),
      virtualizer: (pick<num>('virtualizer') ?? d.virtualizer).toDouble(),
      autoEqProfileId: pick<String>('autoEqProfileId'),
      delimiters: json['delimiters'] is Map ? DelimiterConfig.fromJson((json['delimiters'] as Map).cast<String, Object?>()) : d.delimiters,
      multipleArtistsSupport: pick<bool>('multipleArtistsSupport') ?? d.multipleArtistsSupport,
      multipleGenresSupport: pick<bool>('multipleGenresSupport') ?? d.multipleGenresSupport,
      alwaysNavigateToFirstArtist: pick<bool>('alwaysNavigateToFirstArtist') ?? d.alwaysNavigateToFirstArtist,
      scanFolders: strs('scanFolders'),
      excludedFolders: strs('excludedFolders'),
      backupInterval: pick<String>('backupInterval') ?? d.backupInterval,
      backupFolder: pick<String>('backupFolder'),
      lastBackupAt: DateTime.tryParse(pick<String>('lastBackupAt') ?? ''),
      showScanProgress: pick<bool>('showScanProgress') ?? d.showScanProgress,
      metadataProviders: strs('metadataProviders').isEmpty ? d.metadataProviders : strs('metadataProviders'),
      lyricsProviders: strs('lyricsProviders').isEmpty ? d.lyricsProviders : strs('lyricsProviders'),
      lastfmApiKey: pick<String>('lastfmApiKey') ?? '',
      onlineLyricsEnabled: pick<bool>('onlineLyricsEnabled') ?? d.onlineLyricsEnabled,
      localeCode: pick<String>('localeCode') ?? d.localeCode,
      lockPitchToSpeed: pick<bool>('lockPitchToSpeed') ?? d.lockPitchToSpeed,
      replayGainPreampMissingDb: (pick<num>('replayGainPreampMissingDb') ??
              d.replayGainPreampMissingDb)
          .toDouble(),
      volumeBoostDb:
          (pick<num>('volumeBoostDb') ?? d.volumeBoostDb).toDouble().clamp(0.0, 24.0),
      reverbPreset: ReverbPreset.fromName(pick<String>('reverbPreset')),
      keepShuffle: pick<bool>('keepShuffle') ?? d.keepShuffle,
      autoPlayOnHeadset: pick<bool>('autoPlayOnHeadset') ?? d.autoPlayOnHeadset,
      miniPlayerExtraControls:
          pick<bool>('miniPlayerExtraControls') ?? d.miniPlayerExtraControls,
      lockscreenArtwork: pick<bool>('lockscreenArtwork') ?? d.lockscreenArtwork,
      lockscreenBlur: pick<bool>('lockscreenBlur') ?? d.lockscreenBlur,
      minDurationMs: pick<int>('minDurationMs') ?? d.minDurationMs,
      maxDurationMs: pick<int>('maxDurationMs') ?? d.maxDurationMs,
      includeSingles: pick<bool>('includeSingles') ?? d.includeSingles,
      recentlyAddedCutoff: _cutoff(json, 'recentlyAddedCutoff', d.recentlyAddedCutoff),
      recentlyPlayedCutoff:
          _cutoff(json, 'recentlyPlayedCutoff', d.recentlyPlayedCutoff),
      playlistExportPath: pick<String>('playlistExportPath'),
      metadataDownloadMode: _metadataMode(json, d),
      useMediaStoreArtwork:
          pick<bool>('useMediaStoreArtwork') ?? d.useMediaStoreArtwork,
      cacheImages: pick<bool>('cacheImages') ?? d.cacheImages,
      crashReporting: pick<bool>('crashReporting') ?? d.crashReporting,
      // Old flat lists upgrade into one category, so nothing pinned is lost.
      shortcutCategories: readShortcutCategories(json),
      // A missing or unknown name falls back to the default, so old settings
      // blobs and renamed enums both load.
      songsSort: SongsSort.values.firstWhere(
        (e) => e.name == pick<String>('songsSort'),
        orElse: () => d.songsSort,
      ),
      albumSort: CollectionSort.values.firstWhere(
        (e) => e.name == pick<String>('albumSort'),
        orElse: () => d.albumSort,
      ),
      artistSort: CollectionSort.values.firstWhere(
        (e) => e.name == pick<String>('artistSort'),
        orElse: () => d.artistSort,
      ),
      genreSort: CollectionSort.values.firstWhere(
        (e) => e.name == pick<String>('genreSort'),
        orElse: () => d.genreSort,
      ),
      folderSort: CollectionSort.values.firstWhere(
        (e) => e.name == pick<String>('folderSort'),
        orElse: () => d.folderSort,
      ),
      playlistSort: PlaylistSort.values.firstWhere(
        (e) => e.name == pick<String>('playlistSort'),
        orElse: () => d.playlistSort,
      ),
    );
  }
}

