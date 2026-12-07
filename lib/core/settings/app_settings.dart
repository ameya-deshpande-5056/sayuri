import 'package:flutter/material.dart';
import '../theme/color_presets.dart';
import 'shortcut_categories.dart';
import 'sort_options.dart';

enum PlaybackEngine { system, ffmpeg }
enum ReplayGainMode { off, track, album }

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
  const DelimiterConfig({this.artists = ',;', this.genres = ',;'});
  final String artists, genres;
  DelimiterConfig copyWith({String? artists, String? genres}) =>
      DelimiterConfig(artists: artists ?? this.artists, genres: genres ?? this.genres);
  Map<String, Object?> toJson() => {'artists': artists, 'genres': genres};
  factory DelimiterConfig.fromJson(Map<String, Object?> json) => DelimiterConfig(
        artists: json['artists'] as String? ?? ',;',
        genres: json['genres'] as String? ?? ',;',
      );
}

enum HomeRowKind {
  shortcuts('Shortcuts'), dailyMixes('Daily mixes'),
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
    this.homeRows = const [HomeRowKind.shortcuts, HomeRowKind.dailyMixes, HomeRowKind.recentAlbums, HomeRowKind.recentSongs, HomeRowKind.onRepeatSongs, HomeRowKind.topArtists, HomeRowKind.forgotten, HomeRowKind.hiddenGems, HomeRowKind.trendingSongs, HomeRowKind.listeningStats, HomeRowKind.pinned],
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
    this.equalizerBands = 10,
    this.equalizerEnabled = false,
    this.equalizerPreset = 'flat',
    List<double>? equalizerGains,
    this.bassBoost = 0.0,
    this.virtualizer = 0.0,
    this.autoEqProfileId,
    this.delimiters = const DelimiterConfig(),
    this.alwaysNavigateToFirstArtist = false,
    this.scanFolders = const [],
    this.excludedFolders = const [],
    this.backupInterval = 'off',
    this.showScanProgress = true,
    this.lastBackupAt,
    this.metadataProviders = const ['itunes','deezer','musicbrainz','coverart'],
    this.lastfmApiKey = '',
    this.onlineLyricsEnabled = true,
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
  final int equalizerBands;
  final bool equalizerEnabled;
  final String equalizerPreset;
  final List<double> equalizerGains;
  final double bassBoost, virtualizer;
  final String? autoEqProfileId;
  final DelimiterConfig delimiters;
  final bool alwaysNavigateToFirstArtist;
  final List<String> scanFolders, excludedFolders;
  final String backupInterval;
  final DateTime? lastBackupAt;
  final bool showScanProgress;
  final List<String> metadataProviders;
  final String lastfmApiKey;
  final bool onlineLyricsEnabled;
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
    String? nowPlayingTheme, bool? showVolumeSlider, int? equalizerBands, bool? equalizerEnabled,
    String? equalizerPreset, List<double>? equalizerGains,
    double? bassBoost, double? virtualizer,     String? autoEqProfileId,
    bool clearAutoEqProfile = false,
    DelimiterConfig? delimiters, bool? alwaysNavigateToFirstArtist, List<String>? scanFolders, List<String>? excludedFolders,
    String? backupInterval, DateTime? lastBackupAt, bool? showScanProgress,
    List<String>? metadataProviders, String? lastfmApiKey, bool? onlineLyricsEnabled,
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
        equalizerBands: equalizerBands ?? this.equalizerBands,
        equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
        equalizerPreset: equalizerPreset ?? this.equalizerPreset,
        equalizerGains: equalizerGains ?? this.equalizerGains,
        bassBoost: bassBoost ?? this.bassBoost, virtualizer: virtualizer ?? this.virtualizer,
        autoEqProfileId: clearAutoEqProfile ? null : (autoEqProfileId ?? this.autoEqProfileId),
        delimiters: delimiters ?? this.delimiters,
        alwaysNavigateToFirstArtist:
            alwaysNavigateToFirstArtist ?? this.alwaysNavigateToFirstArtist,
        scanFolders: scanFolders ?? this.scanFolders,
        excludedFolders: excludedFolders ?? this.excludedFolders,
        backupInterval: backupInterval ?? this.backupInterval,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        showScanProgress: showScanProgress ?? this.showScanProgress,
        metadataProviders: metadataProviders ?? this.metadataProviders,
        lastfmApiKey: lastfmApiKey ?? this.lastfmApiKey,
        onlineLyricsEnabled: onlineLyricsEnabled ?? this.onlineLyricsEnabled,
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
    'equalizerBands': equalizerBands, 'equalizerEnabled': equalizerEnabled,
    'equalizerPreset': equalizerPreset, 'equalizerGains': equalizerGains,
    'bassBoost': bassBoost, 'virtualizer': virtualizer, 'autoEqProfileId': autoEqProfileId,
    'delimiters': delimiters.toJson(),
    'alwaysNavigateToFirstArtist': alwaysNavigateToFirstArtist,
    'scanFolders': scanFolders,
    'excludedFolders': excludedFolders, 'backupInterval': backupInterval,
    'lastBackupAt': lastBackupAt?.toIso8601String(), 'showScanProgress': showScanProgress,
    'metadataProviders': metadataProviders, 'lastfmApiKey': lastfmApiKey,
    'onlineLyricsEnabled': onlineLyricsEnabled,
    'shortcutCategories': shortcutCategories.map((c) => c.toJson()).toList(),
    'songsSort': songsSort.name, 'albumSort': albumSort.name,
    'artistSort': artistSort.name, 'genreSort': genreSort.name,
    'folderSort': folderSort.name, 'playlistSort': playlistSort.name,
  };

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
      homeRows: strs('homeRows').isEmpty ? d.homeRows : HomeRowKind.values.where((e) => strs('homeRows').contains(e.name)).toList(),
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
      equalizerBands: pick<int>('equalizerBands') ?? d.equalizerBands,
      equalizerEnabled: pick<bool>('equalizerEnabled') ?? d.equalizerEnabled,
      equalizerPreset: pick<String>('equalizerPreset') ?? d.equalizerPreset,
      equalizerGains: dbl('equalizerGains').length == 32 ? dbl('equalizerGains') : d.equalizerGains,
      bassBoost: (pick<num>('bassBoost') ?? d.bassBoost).toDouble(),
      virtualizer: (pick<num>('virtualizer') ?? d.virtualizer).toDouble(),
      autoEqProfileId: pick<String>('autoEqProfileId'),
      delimiters: json['delimiters'] is Map ? DelimiterConfig.fromJson((json['delimiters'] as Map).cast<String, Object?>()) : d.delimiters,
      alwaysNavigateToFirstArtist: pick<bool>('alwaysNavigateToFirstArtist') ?? d.alwaysNavigateToFirstArtist,
      scanFolders: strs('scanFolders'),
      excludedFolders: strs('excludedFolders'),
      backupInterval: pick<String>('backupInterval') ?? d.backupInterval,
      lastBackupAt: DateTime.tryParse(pick<String>('lastBackupAt') ?? ''),
      showScanProgress: pick<bool>('showScanProgress') ?? d.showScanProgress,
      metadataProviders: strs('metadataProviders').isEmpty ? d.metadataProviders : strs('metadataProviders'),
      lastfmApiKey: pick<String>('lastfmApiKey') ?? '',
      onlineLyricsEnabled: pick<bool>('onlineLyricsEnabled') ?? d.onlineLyricsEnabled,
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

