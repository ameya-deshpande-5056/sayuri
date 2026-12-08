// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Sayuri';

  @override
  String get navHome => 'Inicio';

  @override
  String get navSongs => 'Canciones';

  @override
  String get navAlbums => 'Álbumes';

  @override
  String get navArtists => 'Artistas';

  @override
  String get navGenres => 'Géneros';

  @override
  String get navPlaylists => 'Listas';

  @override
  String get navFolders => 'Carpetas';

  @override
  String get drawerSettings => 'Ajustes';

  @override
  String get drawerEqualizer => 'Ecualizador';

  @override
  String get drawerSleepTimer => 'Temporizador';

  @override
  String get drawerStats => 'Estadísticas';

  @override
  String get drawerBackup => 'Copia de seguridad';

  @override
  String get drawerWidgets => 'Widgets de inicio';

  @override
  String get drawerAbout => 'Acerca de';

  @override
  String get drawerChangelog => 'Novedades';

  @override
  String get search => 'Buscar';

  @override
  String get searchHint => 'Busca tu música';

  @override
  String get settings => 'Ajustes';

  @override
  String get sectionAppearance => 'Apariencia';

  @override
  String get sectionPlayback => 'Reproducción';

  @override
  String get sectionLibrary => 'Biblioteca';

  @override
  String get sectionLyrics => 'Letras';

  @override
  String get sectionTags => 'Etiquetas';

  @override
  String get sectionBackup => 'Copia';

  @override
  String get sectionAbout => 'Acerca de';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get cancel => 'Cancelar';

  @override
  String get save => 'Guardar';

  @override
  String get delete => 'Eliminar';

  @override
  String get done => 'Listo';

  @override
  String get queue => 'A continuación';

  @override
  String get nowPlaying => 'Reproduciendo';

  @override
  String get share => 'Compartir';

  @override
  String get editTags => 'Editar etiquetas';

  @override
  String mergeTitle(String source) {
    return 'Combinar desde $source';
  }

  @override
  String get mergeSubtitle =>
      'Marca los valores que quieres del origen en línea';

  @override
  String get yours => 'Tuyo';

  @override
  String get source => 'Origen';

  @override
  String songCount(int count) {
    return '$count canciones';
  }
}
