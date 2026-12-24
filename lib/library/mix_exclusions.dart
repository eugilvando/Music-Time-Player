import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';
import 'local_metadata.dart';
import 'library_desk.dart';

/// Something that the app no longer chooses by itself.
class MixException {
  const MixException(this.kind, this.key, this.name, this.detail);

  /// `song`, `album` or `artist`.
  final String kind;

  /// By the names, and not by the file, which may be moved or converted.
  final String key;
  final String name, detail;

  static MixException song(Track track) => MixException(
    'song',
    songKeyOf(track),
    track.title,
    track.mainArtist,
  );
  static MixException album(Track track) => MixException(
    'album',
    albumKey(track),
    track.album,
    track.albumArtistNames.firstOrNull ?? track.mainArtist,
  );
  static MixException artist(String name) =>
      MixException('artist', artistNameKey(name), name, '');

  static String songKeyOf(Track track) =>
      '${matchKey(track.mainArtist)}\u0000${matchKey(track.title)}\u0000${matchKey(track.album)}';
}

/// Which songs of a library are out, away from the interface.
/// With a song of each one, for its picture.
(List<String>, Map<(String, String), int>) _outOf(
  CatalogIndex index,
  Map<String, Set<String>> keys,
) {
  final ids = <String>[], samples = <(String, String), int>{};
  for (final (i, track) in index.tracks.indexed) {
    if (!_isOut(track, keys)) continue;
    ids.add(track.id);
    for (final item in [
      MixException.song(track),
      MixException.album(track),
      for (final name in track.mainArtists) MixException.artist(name),
    ]) {
      if (!(keys[item.kind]?.contains(item.key) ?? false)) continue;
      final key = (item.kind, item.key), before = samples[key];
      if (before == null || !index.tracks[before].hasArtwork) samples[key] = i;
    }
  }
  return (ids, samples);
}

bool _isOut(Track track, Map<String, Set<String>> keys) =>
    (keys['artist']?.isNotEmpty ?? false) &&
        track.mainArtists.any((a) => keys['artist']!.contains(artistNameKey(a))) ||
    (keys['album']?.isNotEmpty ?? false) &&
        track.album.isNotEmpty &&
        keys['album']!.contains(albumKey(track)) ||
    (keys['song']?.isNotEmpty ?? false) &&
        keys['song']!.contains(MixException.songKeyOf(track));

/// Songs, albums and artists left out of mixes, radios and suggestions. They
/// stay in the library, in the playlists and in the searches.
class MixExclusions extends ChangeNotifier {
  MixExclusions(this.store, this.library, {LibraryDesk? desk})
    : desk = desk ?? LibraryDesk.shared;
  final LibraryStore store;
  final List<Track> Function() library;
  final LibraryDesk desk;

  /// The one of the open app.
  static MixExclusions? shared;

  static const table =
      'CREATE TABLE IF NOT EXISTS mix_exclusions(kind TEXT NOT NULL,key TEXT NOT NULL,name TEXT NOT NULL,detail TEXT NOT NULL,at INTEGER NOT NULL,PRIMARY KEY(kind,key))';

  /// The last one first.
  List<MixException> items = const [];

  /// The songs of the library that are out. Empty for almost everyone, and
  /// then nothing is worked out.
  Set<String> ids = const {};
  Map<(String, String), Track> samples = const {};
  bool _disposed = false;

  /// Set by the app: takes something out, or back, and says so.
  Future<void> Function(List<MixException> items)? onToggle;

  bool has(MixException item) =>
      items.any((i) => i.kind == item.kind && i.key == item.key);
  bool out(Track track) => ids.isNotEmpty && ids.contains(track.id);

  Future<void> load() async {
    await store.database.execute(table);
    items = [
      for (final row in await store.database.query(
        'mix_exclusions',
        orderBy: 'at DESC,name',
      ))
        MixException(
          row['kind'] as String,
          row['key'] as String,
          row['name'] as String,
          row['detail'] as String,
        ),
    ];
    await libraryChanged(tell: _known || items.isNotEmpty);
    _known = items.isNotEmpty;
  }

  bool _known = false;
  int _ticket = 0;

  /// The songs may be others now.
  Future<void> libraryChanged({bool tell = false}) async {
    final ticket = ++_ticket;
    final keys = <String, Set<String>>{};
    for (final item in items) {
      (keys[item.kind] ??= {}).add(item.key);
    }
    final own = keys.isEmpty ? const <Track>[] : List.of(library());
    final (found, places) = own.isEmpty
        ? (const <String>[], const <(String, String), int>{})
        : await desk.askTracks(own, _outOf, keys);
    if (_disposed || ticket != _ticket) return;
    final next = found.toSet();
    samples = {
      for (final MapEntry(:key, :value) in places.entries) key: own[value],
    };
    final changed = !setEquals(ids, next);
    if (changed) ids = next;
    if (changed || tell) notifyListeners();
  }

  Future<void> add(Iterable<MixException> values) async {
    await store.database.execute(table);
    final at = DateTime.now().millisecondsSinceEpoch;
    await store.database.transaction((txn) async {
      for (final item in values) {
        await txn.insert('mix_exclusions', {
          'kind': item.kind,
          'key': item.key,
          'name': item.name,
          'detail': item.detail,
          'at': at,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await load();
  }

  Future<void> remove(Iterable<MixException> values) async {
    await store.database.transaction((txn) async {
      for (final item in values) {
        await txn.delete(
          'mix_exclusions',
          where: 'kind=? AND key=?',
          whereArgs: [item.kind, item.key],
        );
      }
    });
    await load();
  }

  /// What a mix asked for by name leaves out: someone who asks for an artist
  /// that is out wants that artist.
  Set<String> besides(Iterable<Track> library, String artist) {
    final key = artistNameKey(artist);
    if (ids.isEmpty ||
        !items.any((i) => i.kind == 'artist' && i.key == key)) {
      return ids;
    }
    return {
      for (final track in library)
        if (ids.contains(track.id) &&
            !track.mainArtists.any((a) => artistNameKey(a) == key))
          track.id,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
