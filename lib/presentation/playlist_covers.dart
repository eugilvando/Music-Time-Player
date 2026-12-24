import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../domain/track.dart';
import '../library/playlist_cover.dart';
import '../library/playlist_folder.dart';
import '../persistence/library_store.dart';
import '../persistence/playlist_songs.dart';
import 'playlist_cover_art.dart';

/// Draws the covers of the playlists made in the app, and draws them again
/// when the name or the songs change. One at a time, some moments after the
/// change: the screens never wait for it.
class PlaylistCovers {
  PlaylistCovers({
    required this.store,
    required this.library,
    required this.face,
    required this.songs,
    this.folder,
    this.ready,
    this.wait = const Duration(milliseconds: 1500),
    Random? random,
  }) : random = random ?? Random();
  final LibraryStore store;
  final List<Track> Function() library;
  final Future<Uint8List?> Function(String artist) face;

  /// "42 músicas", in the language of the app.
  final String Function(int count) songs;
  final PlaylistFolder? Function()? folder;

  /// False while the library is being written by something bigger.
  final bool Function()? ready;
  final Duration wait;
  final Random random;

  /// The one of the open app.
  static PlaylistCovers? shared;

  Timer? _timer;
  bool _running = false, _again = false, _closed = false;
  int _color = -1;

  /// Changes with each one drawn by itself.
  final changes = ValueNotifier(0);

  /// How many were drawn, for the tests.
  int get drawn => changes.value;

  void start() {
    store
      ..playlistMade = begin
      ..playlistsVersion.addListener(_changed);
    _changed();
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    store.playlistsVersion.removeListener(_changed);
    if (store.playlistMade == begin) store.playlistMade = null;
    if (identical(shared, this)) shared = null;
  }

  void _changed() {
    if (_closed) return;
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(sync()));
  }

  /// Neighbors do not repeat the color.
  int nextColor() {
    _color = _color < 0
        ? random.nextInt(CoverStyle.colors)
        : (_color + 1 + random.nextInt(CoverStyle.colors - 1)) %
              CoverStyle.colors;
    return _color;
  }

  /// A playlist was made here: it gets a cover as soon as it has its songs.
  Future<void> begin(int id) async {
    try {
      await store.database.execute(playlistNotesTable);
      await store.database.rawInsert(
        'INSERT INTO playlist_notes(playlist_id,cover) VALUES(?,?) ON CONFLICT(playlist_id) DO UPDATE SET cover=COALESCE(cover,excluded.cover)',
        [id, CoverStyle(color: nextColor()).encode()],
      );
      _changed();
    } catch (_) {
      // Without it the playlist shows the four covers.
    }
  }

  Future<CoverStyle?> styleOf(int id) async {
    await store.database.execute(playlistNotesTable);
    final rows = await store.database.query(
      'playlist_notes',
      columns: ['cover'],
      where: 'playlist_id=?',
      whereArgs: [id],
    );
    return CoverStyle.decode(rows.firstOrNull?['cover'] as String?);
  }

  Future<List<Track>> tracksOf(int id) async =>
      _songs(await store.playlistTrackIds(id));

  List<Track> _songs(List<String> ids) {
    final wanted = ids.toSet(), found = <String, Track>{};
    for (final track in library()) {
      if (wanted.contains(track.id)) found[track.id] = track;
    }
    return [for (final id in ids) ?found[id]];
  }

  Future<CoverStuff> stuffOf(List<Track> tracks) =>
      CoverStuff.of(tracks, cover: store.trackCover, face: face);

  static String _stamp(String name, List<String> ids) => sha1
      .convert(utf8.encode('$name\u0000${ids.join('\u0000')}'))
      .toString()
      .substring(0, 16);

  /// Draws what is behind.
  Future<void> sync() async {
    if (_closed) return;
    if (ready?.call() == false) return _changed();
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      await store.database.execute(playlistNotesTable);
      final rows = await store.database.rawQuery(
        'SELECT p.id,p.name,n.cover,p.cover IS NOT NULL AS has FROM playlist_notes n JOIN playlists p ON p.id=n.playlist_id WHERE n.cover IS NOT NULL ORDER BY p.id DESC',
      );
      for (final row in rows) {
        if (_closed) return;
        final id = row['id'] as int, name = row['name'] as String;
        final style = CoverStyle.decode(row['cover'] as String?);
        if (style == null) continue;
        final ids = await store.playlistTrackIds(id);
        final stamp = _stamp(name, ids);
        if (row['has'] == 1 && style.drawn == stamp) continue;
        await _draw(id, name, ids, style.copy(drawn: stamp), row['cover']);
        // The screen goes first.
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    } catch (_) {
      // Tried again with the next change.
    } finally {
      _running = false;
      if (_again && !_closed) {
        _again = false;
        _changed();
      }
    }
  }

  Future<void> _draw(
    int id,
    String name,
    List<String> ids,
    CoverStyle style,
    Object? before,
  ) async {
    final stuff = await stuffOf(_songs(ids));
    try {
      final model =
          style.model ??
          style.another(random, photo: stuff.photo != null).model!;
      final made = style.copy(
        // An empty playlist is only a name; the songs choose the rest.
        model: style.model ?? (ids.isEmpty ? null : model),
      );
      final bytes = await PlaylistCoverPainter(
        style: made,
        name: name,
        stuff: stuff,
        songs: songs(stuff.count),
      ).png();
      if (_closed) return;
      // Something else may have been chosen meanwhile.
      await store.setPlaylistCover(
        id,
        bytes,
        made: made.encode(),
        onlyOver: before as String?,
      );
      changes.value++;
    } finally {
      stuff.dispose();
    }
  }

  /// Uses [style] in a playlist. The answer takes it back.
  Future<Future<void> Function()> use(
    int id,
    String name,
    CoverStyle style,
  ) async {
    final picture = await store.playlistCover(id);
    final before = await styleOf(id);
    final ids = await store.playlistTrackIds(id);
    final stuff = await stuffOf(_songs(ids));
    try {
      final made = style.copy(drawn: _stamp(name, ids));
      await store.setPlaylistCover(
        id,
        await PlaylistCoverPainter(
          style: made,
          name: name,
          stuff: stuff,
          songs: songs(stuff.count),
        ).png(),
        made: made.encode(),
      );
    } finally {
      stuff.dispose();
    }
    return () => store.setPlaylistCover(id, picture, made: before?.encode());
  }

  /// The picture the person has for it in the folder of playlists.
  Future<Uint8List?> folderPicture(int id) async =>
      folder?.call()?.ownPicture(id);
}
