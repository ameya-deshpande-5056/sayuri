import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/l10n/generated/app_localizations.dart';

void main() {
  test('ships every advertised locale', () {
    final codes = AppLocalizations.supportedLocales.map((l) => l.languageCode);
    expect(codes, containsAll(['en', 'hi', 'es']));
  });

  test('navigation and settings strings are translated', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final hi = await AppLocalizations.delegate.load(const Locale('hi'));
    final es = await AppLocalizations.delegate.load(const Locale('es'));

    expect(en.navSongs, 'Songs');
    expect(hi.navSongs, 'गाने');
    expect(es.navSongs, 'Canciones');
    expect(en.settings, 'Settings');
    expect(hi.settings, 'सेटिंग्स');
    expect(es.mergeSubtitle, isNotEmpty);
    expect(hi.songCount(3), contains('3'));
  });

  test('delegates do not claim unknown locales', () {
    expect(AppLocalizations.delegate.isSupported(const Locale('en')), isTrue);
    expect(AppLocalizations.delegate.isSupported(const Locale('xx')), isFalse);
  });
}
