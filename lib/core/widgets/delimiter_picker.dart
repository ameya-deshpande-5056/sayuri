import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../router/app_router.dart';
import '../settings/settings_controller.dart';

/// Opens the artist page directly when [rawArtist] resolves to a single artist
/// (or when `alwaysNavigateToFirstArtist` is enabled); otherwise shows a
/// picker dialog so the listener can choose which artist to open.
Future<void> openArtistPicker(
  BuildContext context,
  WidgetRef ref,
  String? rawArtist, {
  VoidCallback? beforeNavigate,
}) async {
  final settings = ref.read(settingsProvider);
  final delimiters = TagDelimiters(
    artists: settings.delimiters.artists,
    genres: settings.delimiters.genres,
    artistWords: settings.delimiters.artistWords,
    multipleArtists: settings.multipleArtistsSupport,
    multipleGenres: settings.multipleGenresSupport,
  );
  final artists = splitArtists(rawArtist, delimiters: delimiters);
  final candidates = artists.isEmpty
      ? [(rawArtist ?? '').trim().isEmpty ? 'Unknown artist' : rawArtist!.trim()]
      : artists;

  String? chosen;
  if (candidates.length == 1 || settings.alwaysNavigateToFirstArtist) {
    chosen = candidates.first;
  } else {
    chosen = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Select artist'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: candidates.length,
            itemBuilder: (context, index) {
              final name = candidates[index];
              return ListTile(
                leading: const Icon(Icons.person_rounded),
                title: Text(name),
                onTap: () => Navigator.pop(dialogCtx, name),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
  if (chosen == null || !context.mounted) return;
  final router = GoRouter.maybeOf(context) ?? appRouter;
  beforeNavigate?.call();
  router.push('/artist?name=${Uri.encodeQueryComponent(chosen)}');
}

/// Opens the genre page directly for a single genre, or shows a picker dialog
/// when [rawGenre] splits into multiple genres.
Future<void> openGenrePicker(
  BuildContext context,
  WidgetRef ref,
  String? rawGenre, {
  VoidCallback? beforeNavigate,
}) async {
  final settings = ref.read(settingsProvider);
  final delimiters = TagDelimiters(
    artists: settings.delimiters.artists,
    genres: settings.delimiters.genres,
    artistWords: settings.delimiters.artistWords,
    multipleArtists: settings.multipleArtistsSupport,
    multipleGenres: settings.multipleGenresSupport,
  );
  final genres = splitGenres(rawGenre, delimiters: delimiters);
  if (genres.isEmpty) return;

  String? chosen;
  if (genres.length == 1) {
    chosen = genres.first;
  } else {
    chosen = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Select genre'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: genres.length,
            itemBuilder: (context, index) {
              final name = genres[index];
              return ListTile(
                leading: const Icon(Icons.category_rounded),
                title: Text(name),
                onTap: () => Navigator.pop(dialogCtx, name),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
  if (chosen == null || !context.mounted) return;
  final router = GoRouter.maybeOf(context) ?? appRouter;
  beforeNavigate?.call();
  router.push('/genre?name=${Uri.encodeQueryComponent(chosen)}');
}
