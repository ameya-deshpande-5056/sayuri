import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/lyrics/data/lyrics_providers.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLyricsProvider implements LyricsProvider {
  _FakeLyricsProvider({required this.id, this.result, this.error});

  @override
  final String id;

  @override
  String get label => id;

  final Lyrics? result;
  final Object? error;

  @override
  Future<Lyrics?> search(Song song) async {
    if (error != null) throw error!;
    return result;
  }
}

Future<(ProviderContainer, int)> _setupContainer(
  List<LyricsProvider> providers,
) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = SayuriDatabase.memory();
  final songId = await database.upsertSong(
    const SongDraft(
      path: '/music/test/song.flac',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
    ),
  );
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      lyricsProvidersProvider.overrideWithValue(providers),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await database.close();
  });
  return (container, songId);
}

void main() {
  test(
      'returns clean not-found message when a reachable provider misses and a fallback throws HandshakeException',
      () async {
    final (container, songId) = await _setupContainer([
      _FakeLyricsProvider(id: 'lrclib', result: null),
      _FakeLyricsProvider(
        id: 'kugou',
        error: const HandshakeException(
          'Handshake error in client (OS Error: CERTIFICATE_VERIFY_FAILED: Hostname mismatch(handshake:cc:298))',
        ),
      ),
    ]);

    final res = await container.read(songLyricsProvider(songId).future);
    expect(res.lyrics.isEmpty, isTrue);
    expect(res.error, 'No lyrics found for this track.');
    expect(res.error, isNot(contains('HandshakeException')));
  });

  test('maps TLS, network, and timeout failures to user-friendly messages',
      () async {
    final (tlsContainer, tlsId) = await _setupContainer([
      _FakeLyricsProvider(
        id: 'lrclib',
        error: const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
      ),
    ]);
    final tlsRes = await tlsContainer.read(songLyricsProvider(tlsId).future);
    expect(
      tlsRes.error,
      'Could not establish a secure connection to the lyrics service.',
    );

    final (netContainer, netId) = await _setupContainer([
      _FakeLyricsProvider(
        id: 'lrclib',
        error: const SocketException('Failed host lookup'),
      ),
    ]);
    final netRes = await netContainer.read(songLyricsProvider(netId).future);
    expect(
      netRes.error,
      'Network unavailable. Check your internet connection and try again.',
    );

    final (timeContainer, timeId) = await _setupContainer([
      _FakeLyricsProvider(
        id: 'lrclib',
        error: TimeoutException('timed out'),
      ),
    ]);
    final timeRes = await timeContainer.read(songLyricsProvider(timeId).future);
    expect(timeRes.error, 'Lyrics request timed out. Please try again.');
  });
}
