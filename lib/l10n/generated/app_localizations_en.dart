// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Sayuri';

  @override
  String get navHome => 'Home';

  @override
  String get navSongs => 'Songs';

  @override
  String get navAlbums => 'Albums';

  @override
  String get navArtists => 'Artists';

  @override
  String get navGenres => 'Genres';

  @override
  String get navPlaylists => 'Playlists';

  @override
  String get navFolders => 'Folders';

  @override
  String get drawerSettings => 'Settings';

  @override
  String get drawerEqualizer => 'Equalizer';

  @override
  String get drawerSleepTimer => 'Sleep timer';

  @override
  String get drawerStats => 'Listening stats';

  @override
  String get drawerBackup => 'Backup & restore';

  @override
  String get drawerWidgets => 'Home screen widgets';

  @override
  String get drawerAbout => 'About';

  @override
  String get drawerChangelog => 'What\'s new';

  @override
  String get search => 'Search';

  @override
  String get searchHint => 'Search your music';

  @override
  String get settings => 'Settings';

  @override
  String get sectionAppearance => 'Appearance';

  @override
  String get sectionPlayback => 'Playback';

  @override
  String get sectionLibrary => 'Library';

  @override
  String get sectionLyrics => 'Lyrics';

  @override
  String get sectionTags => 'Tags';

  @override
  String get sectionBackup => 'Backup';

  @override
  String get sectionAbout => 'About';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get done => 'Done';

  @override
  String get queue => 'Up next';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get share => 'Share';

  @override
  String get editTags => 'Edit tags';

  @override
  String mergeTitle(String source) {
    return 'Merge from $source';
  }

  @override
  String get mergeSubtitle => 'Tick the values to keep from the online source';

  @override
  String get yours => 'Yours';

  @override
  String get source => 'Source';

  @override
  String songCount(int count) {
    return '$count songs';
  }
}
