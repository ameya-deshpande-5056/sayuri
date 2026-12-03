import 'package:flutter/material.dart';
import '../theme/color_presets.dart';

enum PlaybackEngine { system, ffmpeg }
enum ReplayGainMode { off, track, album }

class DelimiterConfig {
  const DelimiterConfig({this.artists = ',;/&', this.genres = ',;'});
  final String artists, genres;
  DelimiterConfig copyWith({String? artists, String? genres}) =>
      DelimiterConfig(artists: artists ?? this.artists, genres: genres ?? this.genres);
  Map<String, Object?> toJson() => {'artists': artists, 'genres': genres};
  factory DelimiterConfig.fromJson(Map<String, Object?> json) => DelimiterConfig(
        artists: json['artists'] as String? ?? ',;/&',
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
    this.dynamicColor = true,
    this.amoled = false,
    this.edgeToEdge = true,
    this.bottomNavItems = const ['home','songs','albums','artists','genres','playlists','folders'],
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
    this.equalizerBands = 10,
    this.equalizerEnabled = false,
    this.equalizerPreset = 'flat',
    List<double>? equalizerGains,
    this.bassBoost = 0.0,
    this.virtualizer = 0.0,
    this.autoEqProfileId,
    this.delimiters = const DelimiterConfig(),
    this.scanFolders = const [],
    this.excludedFolders = const [],
    this.backupInterval = 'off',
    this.showScanProgress = true,
    this.lastBackupAt,
    this.metadataProviders = const ['itunes','deezer','musicbrainz','coverart'],
    this.lastfmApiKey = '',
    this.onlineLyricsEnabled = true,
    this.homePinnedShortcuts = const ['search','shuffle','favorites','mostPlayed'],
  }) : equalizerGains = equalizerGains ?? List.filled(32, 0.0);

  final ThemeMode themeMode;
  final AccentPreset accentPreset;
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
  final int equalizerBands;
  final bool equalizerEnabled;
  final String equalizerPreset;
  final List<double> equalizerGains;
  final double bassBoost, virtualizer;
  final String? autoEqProfileId;
  final DelimiterConfig delimiters;
  final List<String> scanFolders, excludedFolders;
  final String backupInterval;
  final DateTime? lastBackupAt;
  final bool showScanProgress;
  final List<String> metadataProviders;
  final String lastfmApiKey;
  final bool onlineLyricsEnabled;
  final List<String> homePinnedShortcuts;

  bool get hasAmoled => amoled;

  AppSettings copyWith({
    ThemeMode? themeMode, AccentPreset? accentPreset, bool? dynamicColor, bool? amoled,
    bool? edgeToEdge, List<String>? bottomNavItems, List<HomeRowKind>? homeRows,
    int? gridCount, PlaybackEngine? engine, bool? gapless, int? crossfadeMs,
    ReplayGainMode? replayGainMode, double? preampDb, bool? pauseOnDuck,
    double? speed, double? pitch, bool? sleepTimerFadeOut, bool? finishTrackOnSleep,
    int? fadeDurationMs, double? lyricsFontScale, String? lyricsAlignment,
    String? nowPlayingTheme, int? equalizerBands, bool? equalizerEnabled,
    String? equalizerPreset, List<double>? equalizerGains,
    double? bassBoost, double? virtualizer,     String? autoEqProfileId,
    bool clearAutoEqProfile = false,
    DelimiterConfig? delimiters, List<String>? scanFolders, List<String>? excludedFolders,
    String? backupInterval, DateTime? lastBackupAt, bool? showScanProgress,
    List<String>? metadataProviders, String? lastfmApiKey, bool? onlineLyricsEnabled,
    List<String>? homePinnedShortcuts,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode, accentPreset: accentPreset ?? this.accentPreset,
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
        equalizerBands: equalizerBands ?? this.equalizerBands,
        equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
        equalizerPreset: equalizerPreset ?? this.equalizerPreset,
        equalizerGains: equalizerGains ?? this.equalizerGains,
        bassBoost: bassBoost ?? this.bassBoost, virtualizer: virtualizer ?? this.virtualizer,
        autoEqProfileId: clearAutoEqProfile ? null : (autoEqProfileId ?? this.autoEqProfileId),
        delimiters: delimiters ?? this.delimiters,
        scanFolders: scanFolders ?? this.scanFolders,
        excludedFolders: excludedFolders ?? this.excludedFolders,
        backupInterval: backupInterval ?? this.backupInterval,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        showScanProgress: showScanProgress ?? this.showScanProgress,
        metadataProviders: metadataProviders ?? this.metadataProviders,
        lastfmApiKey: lastfmApiKey ?? this.lastfmApiKey,
        onlineLyricsEnabled: onlineLyricsEnabled ?? this.onlineLyricsEnabled,
        homePinnedShortcuts: homePinnedShortcuts ?? this.homePinnedShortcuts,
      );

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name, 'accentPreset': accentPreset.name,
    'dynamicColor': dynamicColor, 'amoled': amoled, 'edgeToEdge': edgeToEdge,
    'bottomNavItems': bottomNavItems, 'homeRows': homeRows.map((e) => e.name).toList(),
    'gridCount': gridCount, 'engine': engine.name, 'gapless': gapless,
    'crossfadeMs': crossfadeMs, 'replayGainMode': replayGainMode.name,
    'preampDb': preampDb, 'pauseOnDuck': pauseOnDuck, 'speed': speed, 'pitch': pitch,
    'sleepTimerFadeOut': sleepTimerFadeOut, 'finishTrackOnSleep': finishTrackOnSleep,
    'fadeDurationMs': fadeDurationMs, 'lyricsFontScale': lyricsFontScale,
    'lyricsAlignment': lyricsAlignment, 'nowPlayingTheme': nowPlayingTheme,
    'equalizerBands': equalizerBands, 'equalizerEnabled': equalizerEnabled,
    'equalizerPreset': equalizerPreset, 'equalizerGains': equalizerGains,
    'bassBoost': bassBoost, 'virtualizer': virtualizer, 'autoEqProfileId': autoEqProfileId,
    'delimiters': delimiters.toJson(), 'scanFolders': scanFolders,
    'excludedFolders': excludedFolders, 'backupInterval': backupInterval,
    'lastBackupAt': lastBackupAt?.toIso8601String(), 'showScanProgress': showScanProgress,
    'metadataProviders': metadataProviders, 'lastfmApiKey': lastfmApiKey,
    'onlineLyricsEnabled': onlineLyricsEnabled, 'homePinnedShortcuts': homePinnedShortcuts,
  };

  factory AppSettings.fromJson(Map<String, Object?> json) {
    T? pick<T>(String key) => json[key] is T ? json[key] as T : null;
    List<String> strs(String key) => (json[key] as List?)?.whereType<String>().toList() ?? const [];
    List<double> dbl(String key) => (json[key] as List?)?.whereType<num>().map((e) => e.toDouble()).toList() ?? const [];
    final d = AppSettings();
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere((e) => e.name == pick<String>('themeMode'), orElse: () => d.themeMode),
      accentPreset: AccentPreset.values.firstWhere((e) => e.name == pick<String>('accentPreset'), orElse: () => d.accentPreset),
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
      equalizerBands: pick<int>('equalizerBands') ?? d.equalizerBands,
      equalizerEnabled: pick<bool>('equalizerEnabled') ?? d.equalizerEnabled,
      equalizerPreset: pick<String>('equalizerPreset') ?? d.equalizerPreset,
      equalizerGains: dbl('equalizerGains').length == 32 ? dbl('equalizerGains') : d.equalizerGains,
      bassBoost: (pick<num>('bassBoost') ?? d.bassBoost).toDouble(),
      virtualizer: (pick<num>('virtualizer') ?? d.virtualizer).toDouble(),
      autoEqProfileId: pick<String>('autoEqProfileId'),
      delimiters: json['delimiters'] is Map ? DelimiterConfig.fromJson((json['delimiters'] as Map).cast<String, Object?>()) : d.delimiters,
      scanFolders: strs('scanFolders'),
      excludedFolders: strs('excludedFolders'),
      backupInterval: pick<String>('backupInterval') ?? d.backupInterval,
      lastBackupAt: DateTime.tryParse(pick<String>('lastBackupAt') ?? ''),
      showScanProgress: pick<bool>('showScanProgress') ?? d.showScanProgress,
      metadataProviders: strs('metadataProviders').isEmpty ? d.metadataProviders : strs('metadataProviders'),
      lastfmApiKey: pick<String>('lastfmApiKey') ?? '',
      onlineLyricsEnabled: pick<bool>('onlineLyricsEnabled') ?? d.onlineLyricsEnabled,
      homePinnedShortcuts: strs('homePinnedShortcuts').isEmpty ? d.homePinnedShortcuts : strs('homePinnedShortcuts'),
    );
  }
}

