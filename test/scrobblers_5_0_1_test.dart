import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:music_time/application/scrobblers.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/persistence/library_store.dart';
import 'package:music_time/presentation/scrobbler_dialog.dart';
import 'package:music_time/sources/microsoft_auth.dart';
import 'package:music_time/sources/provider_connections.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryVault implements SecretVault {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  testWidgets('each service says how it is doing, and can be stopped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'lastfm.profile_user': 'gil',
      'lastfm.scrobbling': true,
      'listenbrainz.scrobbling': false,
      'listenbrainz.now_playing': false,
    });
    final prefs = await SharedPreferences.getInstance();
    late LibraryStore store;
    late ProviderConnections providers;
    await tester.runAsync(() async {
      store = await LibraryStore.open(':memory:');
      await store.addTracks(const [
        Track(id: 'a', title: 'Song', artist: 'Artist', localPath: 'a.mp3'),
      ]);
      for (final (id, status) in [('1', 'sent'), ('2', 'pending')]) {
        await store.database.insert('scrobble_outbox', {
          'id': id,
          'track_id': 'a',
          'title': 'Song',
          'artist': 'Artist',
          'album': '',
          'started_at': '2026-12-01T12:00:00.000Z',
          'duration_ms': 200000,
          'status': status,
        });
      }
      providers = ProviderConnections(
        prefs,
        store,
        vault: MemoryVault(),
        client: MockClient((_) async => throw StateError(jsonEncode('no'))),
      );
      await providers.listenBrainz.initialize();
      expect(anyScrobbler(providers), isFalse);
      providers
        ..lastfmConnected = true
        ..listenBrainz.user = 'gilbrainz';
    });
    expect(anyScrobbler(providers), isTrue);
    expect(scrobbling(providers), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showScrobblers(
              context,
              providers: providers,
              offline: false,
              onSettings: () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    await tester.tap(find.text('open'));
    await settle();
    expect(tester.takeException(), isNull);
    expect(find.text('Last.fm'), findsOneWidget);
    expect(find.text('ListenBrainz'), findsOneWidget);
    expect(find.text('Enviando'), findsOneWidget);
    expect(find.text('Envio desligado'), findsOneWidget);
    expect(find.text('1 reprodução esperando para ser enviada'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scrobbler.Last.fm.send')));
    await settle();
    expect(prefs.getBool('lastfm.scrobbling'), isFalse);
    expect(scrobbling(providers), isFalse);
    expect(find.text('Envio desligado'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
    providers.dispose();
    await tester.runAsync(store.close);
  });
}
