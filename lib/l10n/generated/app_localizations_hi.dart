// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get appTitle => 'सायुरी';

  @override
  String get navHome => 'होम';

  @override
  String get navSongs => 'गाने';

  @override
  String get navAlbums => 'एल्बम';

  @override
  String get navArtists => 'कलाकार';

  @override
  String get navGenres => 'शैलियाँ';

  @override
  String get navPlaylists => 'प्लेलिस्ट';

  @override
  String get navFolders => 'फ़ोल्डर';

  @override
  String get drawerSettings => 'सेटिंग्स';

  @override
  String get drawerEqualizer => 'इक्वलाइज़र';

  @override
  String get drawerSleepTimer => 'स्लीप टाइमर';

  @override
  String get drawerStats => 'सुनने के आँकड़े';

  @override
  String get drawerBackup => 'बैकअप और पुनर्स्थापना';

  @override
  String get drawerWidgets => 'होम स्क्रीन विजेट';

  @override
  String get drawerAbout => 'परिचय';

  @override
  String get drawerChangelog => 'नया क्या है';

  @override
  String get search => 'खोजें';

  @override
  String get searchHint => 'अपना संगीत खोजें';

  @override
  String get settings => 'सेटिंग्स';

  @override
  String get sectionAppearance => 'रूप';

  @override
  String get sectionPlayback => 'प्लेबैक';

  @override
  String get sectionLibrary => 'लाइब्रेरी';

  @override
  String get sectionLyrics => 'बोल';

  @override
  String get sectionTags => 'टैग';

  @override
  String get sectionBackup => 'बैकअप';

  @override
  String get sectionAbout => 'परिचय';

  @override
  String get language => 'भाषा';

  @override
  String get languageSystem => 'सिस्टम';

  @override
  String get cancel => 'रद्द करें';

  @override
  String get save => 'सहेजें';

  @override
  String get delete => 'हटाएँ';

  @override
  String get done => 'हो गया';

  @override
  String get queue => 'आगे';

  @override
  String get nowPlaying => 'अभी चल रहा है';

  @override
  String get share => 'साझा करें';

  @override
  String get editTags => 'टैग बदलें';

  @override
  String mergeTitle(String source) {
    return '$source से मिलाएँ';
  }

  @override
  String get mergeSubtitle => 'ऑनलाइन स्रोत से रखने वाले मान चुनें';

  @override
  String get yours => 'आपका';

  @override
  String get source => 'स्रोत';

  @override
  String songCount(int count) {
    return '$count गाने';
  }
}
