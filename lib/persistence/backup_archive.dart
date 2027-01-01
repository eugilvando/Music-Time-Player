import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/track.dart';
import '../sources/microsoft_auth.dart';
import '../sources/additional_sources.dart'
    show hasGoogleSource, ownCloudPreference;
import '../sources/microsoft_sources.dart';
import 'app_data.dart';
import 'library_store.dart';
import '../library/mix_exclusions.dart';
import 'playlist_songs.dart';
import 'scrobble_archive.dart';

const backupSections = <String, String>{
  'library': 'Biblioteca',
  'playlists': 'Playlists',
  'favorites': 'Favoritos',
  'history': 'Histórico',
  'queue': 'Fila de reprodução',
  'preferences': 'Preferências',
  'artwork': 'Capas',
  'providers': 'Fontes e IDs de aplicativo',
  'credentials': 'Credenciais e sessões',
};

/// What a restoration did, for the person to check.
class RestoreReport {
  RestoreReport();
  int tracksAdded = 0, tracksUpdated = 0;
  int playlistsAdded = 0, playlistsKept = 0;
  int favorites = 0, plays = 0, scrobbles = 0;

  /// References to songs that are not in this library.
  int missing = 0;

  /// Preferences of another version that this one does not understand.
  int skippedPreferences = 0;

  /// Accounts whose passwords this computer did not accept to keep.
  int lostSecrets = 0;

  /// Songs in folders of another system: they are not here.
  int elsewhere = 0;
}

/// A playlist of a backup. What is not in the library goes with its names.
typedef SavedPlaylist = ({String name, List<PlaylistPlace> places});

/// Content of an archive, shown before anything is restored.
class BackupSummary {
  const BackupSummary({
    this.createdAt,
    this.app,
    required this.counts,
    required this.sections,
  });
  final DateTime? createdAt;

  /// Version of the app that wrote it.
  final String? app;
  final Map<String, int> counts;
  final Set<String> sections;

  factory BackupSummary.of(Map<String, dynamic> archive) {
    final doc = archive['document'] as Map, tables = doc['tables'] as Map;
    final extras = archive['extras'] as Map? ?? const {};
    int rows(String table) => (tables[table] as List?)?.length ?? 0;
    final info = archive['info'] as Map? ?? const {};
    final smart = extras['smart_playlists'];
    return BackupSummary(
      createdAt: DateTime.tryParse(
        '${info['createdAt'] ?? doc['createdAt']}',
      )?.toLocal(),
      app: info['app'] is String ? info['app'] as String : null,
      sections: (archive['sections'] as List).cast<String>().toSet(),
      counts: {
        'library': rows('tracks'),
        'playlists':
            rows('playlists') + (smart is List ? smart.length : 0),
        'favorites':
            rows('favorites') +
            (((doc['preferences'] as Map)['collections.favorites'] as List?)
                    ?.length ??
                0),
        'history':
            rows('history') +
            (((extras['scrobbles'] as Map?)?['rows'] as List?)?.length ?? 0),
        'queue': rows('queue'),
        'preferences': (doc['preferences'] as Map).length,
      },
    );
  }
}

abstract class BackupArtworkSource {
  Stream<Map<String, Object?>> artworks();
  Future<Uint8List?> cover(String table, Object id);
}

/// Archive credentials are only ever written inside authenticated encryption.
/// Decrypted data is kept in memory and is never staged for a later restart.
class BackupArchive {
  /// Whether paths here are the ones of Windows. A test may change it.
  static bool windows = Platform.isWindows;
  static final _windowsPath = RegExp(r'^([A-Za-z]:[\\/]|\\\\)');

  /// A file in a folder of another system, which cannot be found here.
  static bool _foreign(Track track) {
    final path = track.localPath;
    if (path == null || track.itemId != null && track.driveId != null) {
      return false;
    }
    return windows ? path.startsWith('/') : _windowsPath.hasMatch(path);
  }

  static const magic = 'MTBACKUP2\n';
  static const iterations = 600000;
  static bool encrypted(List<int> bytes) =>
      bytes.length >= magic.length &&
      ascii.decode(bytes.sublist(0, magic.length), allowInvalid: true) == magic;

  static bool providerKey(String key) =>
      key == 'microsoft.sources' ||
      key == 'additional_sources' ||
      const {
        'lastfm.profile_user',
        'lastfm.recommendations',
        'integrations.local_only',
        'musicbrainz.enabled',
        'listenbrainz.scrobbling',
        'listenbrainz.now_playing',
        'lastfm.now_playing',
        'lastfm.scrobbling',
        'lastfm.index_auto',
        'lastfm.index_delay_seconds',
      }.contains(key) ||
      RegExp(
        r'^microsoft\.(?:source\.[A-Za-z0-9_-]{16,80}\.)?(?:client_id|label|folder_id|folder_name|folder_path|folder_drive_id|folder_selected|visible)$',
      ).hasMatch(key);

  /// Preferences of the integrations that older versions refuse in
  /// `providers`: they travel in `extras`, which those versions ignore.
  static const laterProviderKeys = {
    'lastfm.pro',
    'lastfm.sync_favorites',
    'listenbrainz.recommendations',
    'listenbrainz.sync_favorites',
    'integrations.unified_history',
  };
  static const smartPlaylists = 'collections.smart_playlists';
  static const _plays = [
    'source', 'user', 'at', 'artist', 'title', 'album', 'duration_ms',
    'mapped_title', 'mapped_artist', //
  ];
  static const _ranges = ['source', 'user', 'start', 'stop'];

  static Set<String> secretKeys(Map<String, Object> config) {
    final keys = <String>{
      'microsoft.session',
      'lastfm.api_key',
      'lastfm.api_secret',
      'lastfm.session',
      'listenbrainz.session',
    };
    for (final id in (config['microsoft.sources'] as List?) ?? const []) {
      if (id is String && validMicrosoftSourceId(id)) {
        keys.add(microsoftSourceSessionKey(id));
      }
    }
    final additional = jsonDecode(
      config['additional_sources'] as String? ?? '[]',
    );
    if (additional is! List) {
      throw const FormatException("Configuração de fonte inválida.");
    }
    for (final row in additional) {
      if (row is! Map ||
          row['id'] is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,100}$').hasMatch(row['id'])) {
        throw const FormatException("Configuração de fonte inválida.");
      }
      keys.add('source.${row['id']}.session');
    }
    return keys;
  }

  static Future<Uint8List> create(
    LibraryStore store,
    SharedPreferences prefs,
    SecretVault vault,
    Set<String> sections, {
    String? password,
    DatabaseExecutor? executor,
    bool retainArtworkReferences = false,
    String? app,
    Map<String, String> artistImages = const {},
  }) async {
    if (sections.isEmpty ||
        sections.contains('artwork') &&
            !sections.contains('library') &&
            !sections.contains('playlists')) {
      throw const FormatException(
        'Selecione biblioteca ou playlists para incluir capas.',
      );
    }
    if (sections.contains('credentials') &&
        (password == null ||
            password.length < 12 ||
            !sections.contains('providers'))) {
      throw const FormatException(
        "Credenciais exigem fontes e senha de pelo menos 12 caracteres.",
      );
    }
    final artwork = sections.contains('artwork');
    if (artwork) {
      final size =
          (await store.database.rawQuery(
                'SELECT ${sections.contains('library') ? '(SELECT COALESCE(SUM(byte_count),0) FROM artworks) + (SELECT COALESCE(SUM(length(cover)),0) FROM tracks)' : '0'} + ${sections.contains('playlists') ? '(SELECT COALESCE(SUM(length(cover)),0) FROM playlists)' : '0'} AS size',
              )).single['size']
              as num;
      if (size > 64 * 1024 * 1024) {
        throw const FormatException(
          "Capas excedem 64 MB. Exporte sem capas; elas podem ser coletadas novamente.",
        );
      }
    }
    Future<Map<String, List<Map<String, Object?>>>> collect(
      DatabaseExecutor txn,
    ) async {
      final result = <String, List<Map<String, Object?>>>{};
      for (final table in AppData.tables) {
        final include = switch (table) {
          'artworks' => artwork && sections.contains('library'),
          'tracks' => sections.any(
            {'library', 'playlists', 'favorites', 'history', 'queue'}.contains,
          ),
          'local_sources' ||
          'local_source_tracks' => sections.contains('library'),
          'playlists' =>
            sections.contains('playlists') || sections.contains('favorites'),
          'playlist_entries' => sections.contains('playlists'),
          'favorites' => sections.contains('favorites'),
          'history' => sections.contains('history'),
          'playback' || 'queue' => sections.contains('queue'),
          _ => false,
        };
        if (!include) {
          result[table] = [];
          continue;
        }
        final columns = [
          for (final column in await txn.rawQuery('PRAGMA table_info($table)'))
            column['name'] as String,
        ];
        if (!artwork || table == 'tracks' && !sections.contains('library')) {
          columns.removeWhere(
            (c) =>
                c == 'cover' || c == 'cover_hash' && !retainArtworkReferences,
          );
        }
        final references = <String>[
          if (sections.contains('playlists'))
            'SELECT track_id FROM playlist_entries WHERE track_id IS NOT NULL',
          if (sections.contains('favorites')) 'SELECT track_id FROM favorites',
          if (sections.contains('history')) 'SELECT track_id FROM history',
          if (sections.contains('queue')) 'SELECT track_id FROM queue',
        ];
        result[table] = await txn.query(
          table,
          columns: columns,
          where: table == 'tracks' && !sections.contains('library')
              ? 'id IN (${references.join(' UNION ')})'
              : null,
        );
      }
      return result;
    }

    final extras = <String, Object?>{};
    Future<Map<String, List<Map<String, Object?>>>> everything(
      DatabaseExecutor txn,
    ) async {
      // Plays read from ListenBrainz and Last.fm: reading them again takes
      // long, and a free Last.fm account no longer can.
      if (sections.contains('history')) {
        for (final (name, table, columns) in [
          ('scrobbles', 'scrobble_archive', _plays),
          ('scrobble_ranges', 'scrobble_ranges', _ranges),
        ]) {
          final known = await txn.rawQuery(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
            [table],
          );
          if (known.isEmpty) continue;
          extras[name] = {
            'columns': columns,
            'rows': [
              for (final row in await txn.query(table, columns: columns))
                [for (final column in columns) row[column]],
            ],
          };
        }
      }
      // What the person left out of the mixes, and how the playlists were made.
      for (final (section, name, table, columns) in [
        ('favorites', 'mix_exclusions', 'mix_exclusions', _exclusions),
        ('playlists', 'playlist_recipes', 'playlist_notes', _recipes),
      ]) {
        if (!sections.contains(section)) continue;
        final known = await txn.rawQuery(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
          [table],
        );
        if (known.isEmpty) continue;
        extras[name] = [
          for (final row in await txn.query(table, columns: columns))
            if (row.values.every((value) => value != null)) row,
        ];
      }
      return collect(txn);
    }

    final rows = executor == null
        ? await store.database.transaction(everything)
        : await everything(executor);
    final config = <String, Object>{
      if (sections.contains('providers'))
        for (final key in prefs.getKeys().where(providerKey))
          key: prefs.get(key)!,
    };
    if (sections.contains('providers')) {
      extras['providers'] = {
        for (final key in laterProviderKeys) key: ?prefs.get(key),
      };
    }
    if (sections.contains('playlists')) {
      extras['smart_playlists'] = _smart(prefs.get(smartPlaylists));
    }
    if (artistImages.isNotEmpty) extras['artist_images'] = artistImages;
    final secrets = <String, String>{};
    if (sections.contains('credentials')) {
      for (final key in secretKeys(config)) {
        final value = await vault.read(key);
        if (value != null) secrets[key] = value;
      }
    }
    final preferences = sections.contains('preferences')
        ? AppData.usablePreferences(prefs)
        : <String, Object>{};
    if (sections.contains('favorites')) {
      preferences['collections.favorites'] =
          prefs.getStringList('collections.favorites') ?? <String>[];
    } else {
      preferences.remove('collections.favorites');
    }
    final createdAt = DateTime.now().toUtc().toIso8601String();
    return Isolate.run(() async {
      final tables = {
        for (final table in rows.entries)
          table.key: [
            for (final row in table.value)
              {
                for (final cell in row.entries)
                  cell.key: cell.value is Uint8List
                      ? {'base64': base64Encode(cell.value as Uint8List)}
                      : cell.value,
              },
          ],
      };
      final doc = {
        'format': 'music_time_backup',
        'version': 1,
        'schema': 17,
        'tables': tables,
        'preferences': preferences,
      };
      final plain = utf8.encode(
        jsonEncode({
          'format': 'music_time_archive',
          'version': 2,
          'sections': sections.toList(),
          'document': doc,
          'providers': config,
          'secrets': secrets,
          // Older versions ignore what follows.
          'info': {'createdAt': createdAt, 'app': app},
          'extras': extras,
        }),
      );
      if (plain.length > AppData.maxExpandedBytes) {
        throw const FormatException("Backup excede 128 MB. Exporte sem capas.");
      }
      final compressed = gzip.encode(plain);
      if (compressed.length > AppData.maxBytes - 1024) {
        throw const FormatException('Backup excede 128 MB. Exporte sem capas.');
      }
      if (password == null) return Uint8List.fromList(compressed);
      final salt = SecretKeyData.random(length: 16).bytes;
      final algorithm = AesGcm.with256bits();
      final nonce = algorithm.newNonce();
      final header = utf8.encode(
        jsonEncode({
          'version': 2,
          'cipher': 'AES-256-GCM',
          'kdf': 'PBKDF2-HMAC-SHA256',
          'iterations': iterations,
          'salt': base64Encode(salt),
          'nonce': base64Encode(nonce),
        }),
      );
      final key = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
      final box = await algorithm.encrypt(
        compressed,
        secretKey: key,
        nonce: nonce,
        aad: header,
      );
      return Uint8List.fromList([
        ...ascii.encode(magic),
        ...header,
        10,
        ...box.cipherText,
        ...box.mac.bytes,
      ]);
    });
  }

  static Future<Map<String, dynamic>> read(
    Uint8List bytes, {
    String? password,
  }) => Isolate.run(() async {
    if (bytes.length > AppData.maxBytes) {
      throw const FormatException('Backup excede 128 MB.');
    }
    List<int> compressed = bytes;
    final protected = encrypted(bytes);
    if (protected) {
      final end = bytes.indexOf(10, magic.length);
      if (end < 0 || end > 1024 || bytes.length < end + 18) {
        throw const FormatException("Cabeçalho de backup inválido.");
      }
      final header = bytes.sublist(magic.length, end);
      final config = jsonDecode(utf8.decode(header));
      if (config is! Map ||
          config['version'] != 2 ||
          config['cipher'] != 'AES-256-GCM' ||
          config['kdf'] != 'PBKDF2-HMAC-SHA256' ||
          config['iterations'] != iterations ||
          password == null) {
        throw const FormatException(
          "Configuração de criptografia incompatível ou senha ausente.",
        );
      }
      final salt = base64Decode(config['salt'] as String),
          nonce = base64Decode(config['nonce'] as String);
      if (salt.length != 16 || nonce.length != 12) {
        throw const FormatException("Cabeçalho de backup inválido.");
      }
      final key = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
      try {
        compressed = await AesGcm.with256bits().decrypt(
          SecretBox(
            bytes.sublist(end + 1, bytes.length - 16),
            nonce: nonce,
            mac: Mac(bytes.sublist(bytes.length - 16)),
          ),
          secretKey: key,
          aad: header,
        );
      } on SecretBoxAuthenticationError {
        throw const FormatException("Senha incorreta ou backup danificado.");
      }
    }
    final isGzip =
        compressed.length > 2 && compressed[0] == 31 && compressed[1] == 139;
    final sink = _LimitedSink();
    if (isGzip) {
      final decoder = gzip.decoder.startChunkedConversion(sink);
      for (var i = 0; i < compressed.length; i += 4096) {
        decoder.add(
          compressed.sublist(i, (i + 4096).clamp(0, compressed.length)),
        );
      }
      decoder.close();
    } else {
      sink.add(compressed);
    }
    final text = utf8.decode(sink.bytes.takeBytes());
    final value = jsonDecode(text);
    if (value is Map<String, dynamic> &&
        value['format'] == 'music_time_backup') {
      final skipped = AppData.dropUnusable(value);
      return {
        'skipped': skipped,
        'sections': backupSections.keys
            .where((s) => s != 'providers' && s != 'credentials')
            .toList(),
        'document': AppData.check(value),
        'providers': <String, Object>{},
        'secrets': <String, String>{},
      };
    }
    if (value is! Map<String, dynamic> ||
        value['format'] != 'music_time_archive' ||
        value['version'] != 2 ||
        value['sections'] is! List ||
        (value['sections'] as List).any(
          (s) => !backupSections.containsKey(s),
        ) ||
        value['providers'] is! Map ||
        value['secrets'] is! Map) {
      throw const FormatException("Formato de backup inválido.");
    }
    value['skipped'] = AppData.dropUnusable(value['document']);
    value['document'] = AppData.check(value['document']);
    if (value['extras'] is! Map) value['extras'] = <String, Object?>{};
    if (value['info'] is! Map) value['info'] = <String, Object?>{};
    final config = Map<String, Object>.from(value['providers'] as Map);
    if (config.entries.any(
      (e) => !providerKey(e.key) || !AppData.validPreference(e.value),
    )) {
      throw const FormatException("Configuração de fonte inválida.");
    }
    final allowed = secretKeys(config);
    if ((value['secrets'] as Map).entries.any(
      (e) => !protected || !allowed.contains(e.key) || e.value is! String,
    )) {
      throw const FormatException("Credenciais inválidas ou sem criptografia.");
    }
    return value;
  });

  /// Merge only selected data. Playlist-only imports resolve tracks by identity;
  /// missing entries stay reviewable and never create an unrequested catalog.
  static Future<int> restore(
    LibraryStore store,
    SharedPreferences prefs,
    SecretVault vault,
    Map<String, dynamic> archive,
    Set<String> sections, {
    RestoreReport? report,
    Future<void> Function(String name, Uint8List bytes)? onArtistImage,
  }) async {
    final done = report ?? RestoreReport();
    if (!sections.every((s) => (archive['sections'] as List).contains(s))) {
      throw const FormatException("Seção de backup indisponível.");
    }
    final doc = AppData.check(archive['document']);
    final extras = archive['extras'] as Map? ?? const {};
    done.skippedPreferences = archive['skipped'] as int? ?? 0;
    final config = Map<String, Object>.from(archive['providers'] as Map);
    final secrets = Map<String, String>.from(archive['secrets'] as Map);
    if (sections.contains('credentials') && !sections.contains('providers')) {
      throw const FormatException("Restaure fontes junto com as credenciais.");
    }
    final changes = <String, Object>{
      if (sections.contains('preferences'))
        ...Map<String, Object>.from(doc['preferences'] as Map),
      if (sections.contains('providers')) ...{
        ...config,
        for (final entry
            in (extras['providers'] as Map? ?? const {}).entries)
          if (laterProviderKeys.contains(entry.key) && entry.value is bool)
            entry.key as String: entry.value as Object,
      },
    };
    // The accounts of the backup come with their menu, even if it was hidden
    // here before.
    if (sections.contains('providers') &&
        ((config['microsoft.client_id'] as String? ?? '').isNotEmpty ||
            (config[microsoftSourcesPreference] as List? ?? const [])
                .isNotEmpty ||
            hasGoogleSource(config['additional_sources']))) {
      changes[ownCloudPreference] = true;
    }
    // Smart playlists are playlists: added to the ones here, not replaced
    // together with the preferences.
    final smart = _smart(
      extras['smart_playlists'] ??
          (doc['preferences'] as Map)[smartPlaylists],
    );
    changes.remove(smartPlaylists);
    if (smart.isNotEmpty &&
        (sections.contains('playlists') ||
            extras['smart_playlists'] == null &&
                sections.contains('preferences'))) {
      final here = _smart(prefs.get(smartPlaylists));
      final known = {for (final list in here) list['id']};
      changes[smartPlaylists] = jsonEncode([
        ...here,
        for (final list in smart)
          if (known.add(list['id'])) list,
      ]);
    }
    if (sections.contains('favorites') &&
        (doc['preferences'] as Map)['collections.favorites'] is List) {
      changes['collections.favorites'] =
          (doc['preferences'] as Map)['collections.favorites'] as Object;
    } else {
      changes.remove('collections.favorites');
    }
    final previous = {for (final key in changes.keys) key: prefs.get(key)};
    final oldSecrets = <String, String?>{};
    if (sections.contains('credentials')) {
      for (final key in secrets.keys) {
        try {
          oldSecrets[key] = await vault.read(key).timeout(_vaultPatience);
        } catch (_) {
          // The system keeps no passwords for this app, or not now.
        }
      }
    }
    var missing = 0;
    try {
      await store.database.transaction((txn) async {
        final tables = doc['tables'] as Map;
        final existing = await txn.query(
          'tracks',
          columns: ['id', 'title', 'artist', 'album', 'path', 'metadata'],
        );
        final ids = <String>{for (final row in existing) row['id'] as String};
        final byIdentity = <String, List<String>>{};
        // The same song in another file, such as one converted to Opus or
        // moved to another account since the backup.
        final bySong = <String, List<String>>{};
        final current = <String, Map<String, Object?>>{};
        for (final row in existing) {
          final track = store.trackFromRow(row);
          current[track.id] = row;
          byIdentity.putIfAbsent(_identity(track), () => []).add(track.id);
          bySong.putIfAbsent(_song(track), () => []).add(track.id);
        }
        final columnsOf = <String, Set<String>>{
          for (final table in AppData.tables)
            table: {
              for (final column in await txn.rawQuery(
                'PRAGMA table_info($table)',
              ))
                column['name'] as String,
            },
        };
        final mapping = <String, String>{};
        final elsewhere = <Object?>{};
        // A column of a newer version is left out instead of failing.
        Map<String, Object?> decodeRow(Map original, [String? table]) => {
          for (final e in original.entries)
            if (table == null || columnsOf[table]!.contains(e.key))
              e.key as String: e.value is Map
                  ? base64Decode(e.value['base64'] as String)
                  : e.value,
        };
        if (sections.contains('library') && sections.contains('artwork')) {
          for (final row in tables['artworks'] as List) {
            final decoded = decodeRow(row as Map, 'artworks');
            final bytes = decoded['bytes'];
            if (bytes is! Uint8List ||
                decoded['byte_count'] != bytes.length ||
                decoded['hash'] != sha256.convert(bytes).toString()) {
              throw const FormatException('Imagem compartilhada inválida.');
            }
            await txn.insert(
              'artworks',
              decoded,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
        final images = archive['_images'] as BackupArtworkSource?;
        if (images != null &&
            sections.contains('library') &&
            sections.contains('artwork')) {
          await for (final row in images.artworks()) {
            await txn.insert(
              'artworks',
              row,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
        var processed = 0;
        for (final original in tables['tracks'] as List) {
          if (++processed % 256 == 0) await Future<void>.delayed(Duration.zero);
          final row = decodeRow(original as Map, 'tracks');
          if (images != null &&
              sections.contains('library') &&
              sections.contains('artwork')) {
            row['cover'] = await images.cover('tracks', row['id']!);
          }
          final track = store.trackFromRow(row);
          final matches = byIdentity[_identity(track)] ?? [];
          final target = ids.contains(track.id) && matches.contains(track.id)
              ? track.id
              : matches.length == 1
              ? matches.single
              : switch (bySong[_song(track)]) {
                  [final only] when matches.isEmpty => only,
                  _ => null,
                };
          if (target != null) {
            mapping[track.id] = target;
            if (sections.contains('library') && current[target] != null) {
              _keepFile(row, current[target]!);
              row.remove('id');
              if (!sections.contains('artwork')) {
                row.remove('cover');
                row.remove('cover_hash');
              }
              await txn.update(
                'tracks',
                row,
                where: 'id=?',
                whereArgs: [target],
              );
              done.tracksUpdated++;
            }
            continue;
          }
          if (!sections.contains('library')) continue;
          if (_foreign(track)) {
            elsewhere.add(track.id);
            done.elsewhere++;
            continue;
          }
          if (ids.contains(track.id) || matches.length > 1) continue;
          if (!sections.contains('artwork')) {
            row.remove('cover');
            row.remove('cover_hash');
          }
          await txn.insert('tracks', row);
          done.tracksAdded++;
          ids.add(track.id);
          mapping[track.id] = track.id;
          byIdentity.putIfAbsent(_identity(track), () => []).add(track.id);
        }
        if (sections.contains('library')) {
          // A folder of another system is not one of this computer.
          final here = <Object?>{}, away = <Object?>{};
          for (final row in tables['local_source_tracks'] as List) {
            (elsewhere.contains((row as Map)['track_id']) ? away : here).add(
              row['source_id'],
            );
          }
          for (final original in tables['local_sources'] as List) {
            final id = (original as Map)['id'];
            if (away.contains(id) && !here.contains(id)) continue;
            await txn.insert(
              'local_sources',
              decodeRow(original, 'local_sources'),
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
          for (final original in tables['local_source_tracks'] as List) {
            final row = decodeRow(original as Map, 'local_source_tracks'),
                id = mapping[original['track_id']];
            if (id == null) continue;
            row['track_id'] = id;
            await txn.insert(
              'local_source_tracks',
              row,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
        final playlistMap = <int, int>{};
        if (sections.contains('favorites') && !sections.contains('playlists')) {
          final current = await txn.query('playlists', columns: ['id', 'name']);
          for (final row in tables['playlists'] as List) {
            final matches = current
                .where((p) => p['name'] == row['name'])
                .toList();
            if (matches.length == 1) {
              playlistMap[row['id'] as int] = matches.single['id'] as int;
            }
          }
        }
        if (sections.contains('playlists')) {
          final entries = <int, List<Map>>{};
          for (final entry in tables['playlist_entries'] as List) {
            (entries[(entry as Map)['playlist_id'] as int] ??= []).add(entry);
          }
          final saved = {
            for (final track in tables['tracks'] as List)
              (track as Map)['id'] as String: track,
          };
          // The playlists here, to add only what is different.
          final songsOf = <int, List<String>>{};
          for (final entry in await txn.rawQuery(
            "SELECT playlist_id,COALESCE(track_id,'?'||original_reference) AS item FROM playlist_entries ORDER BY playlist_id,ordinal,id",
          )) {
            (songsOf[entry['playlist_id'] as int] ??= []).add(
              '${entry['item']}',
            );
          }
          final here = {
            for (final row in await txn.rawQuery(
              'SELECT id,name,cover IS NOT NULL AS pictured FROM playlists ORDER BY id DESC',
            ))
              (row['name'] as String).toLowerCase(): row,
          };
          for (final original in tables['playlists'] as List) {
            final row = decodeRow(original as Map, 'playlists');
            final oldId = row.remove('id') as int;
            if (images != null && sections.contains('artwork')) {
              final cover = await images.cover('playlists', oldId);
              if (cover != null) row['cover'] = cover;
            }
            if (!sections.contains('artwork')) row.remove('cover');
            var lost = 0;
            final items = <Map<String, Object?>>[];
            final ordered = [...?entries[oldId]]
              ..sort(
                (a, b) => (a['ordinal'] as int).compareTo(b['ordinal'] as int),
              );
            for (final originalEntry in ordered) {
              final entry = decodeRow(originalEntry, 'playlist_entries')
                ..remove('id');
              final oldTrack = entry['track_id'] as String?;
              entry['track_id'] = mapping[oldTrack];
              if (entry['track_id'] != null && oldTrack != null) {
                _references[entry] =
                    (saved[oldTrack]?['path'] ?? oldTrack) as Object;
              }
              if (entry['track_id'] == null) {
                lost++;
                if (entry['original_reference'] is! String ||
                    (entry['original_reference'] as String).trim().isEmpty) {
                  final originalTrack = saved[oldTrack];
                  entry['original_reference'] =
                      originalTrack?['path'] ?? oldTrack ?? 'unresolved';
                  entry['import_title'] ??= originalTrack?['title'];
                  entry['import_artist'] ??= originalTrack?['artist'];
                }
                entry['resolution_reason'] = 'Track not found in this library';
              }
              items.add(entry);
            }
            final name = row['name'] as String;
            final twin = here[name.toLowerCase()];
            if (twin != null) {
              final same = _equal(songsOf[twin['id']] ?? const [], [
                for (final e in items)
                  '${e['track_id'] ?? '?${e['original_reference']}'}',
              ]);
              if (same) {
                playlistMap[oldId] = twin['id'] as int;
                if (row['cover'] != null && twin['pictured'] != 1) {
                  await txn.update(
                    'playlists',
                    {'cover': row['cover']},
                    where: 'id=?',
                    whereArgs: [twin['id']],
                  );
                }
                done.playlistsKept++;
                continue;
              }
              // The same one restored before its songs were here: they take
              // their places.
              if (await _complete(txn, twin['id'] as int, items)) {
                playlistMap[oldId] = twin['id'] as int;
                missing += lost;
                done.playlistsKept++;
                continue;
              }
              // Another version of it: both stay, with names that tell them
              // apart.
              var other = '$name (backup)', suffix = 2;
              while (here.containsKey(other.toLowerCase())) {
                other = '$name (backup ${suffix++})';
              }
              row['name'] = other;
            }
            final id = await txn.insert('playlists', row);
            here[(row['name'] as String).toLowerCase()] = {
              'id': id,
              'pictured': row['cover'] == null ? 0 : 1,
            };
            songsOf[id] = [
              for (final e in items)
                '${e['track_id'] ?? '?${e['original_reference']}'}',
            ];
            playlistMap[oldId] = id;
            missing += lost;
            done.playlistsAdded++;
            final batch = txn.batch();
            for (final entry in items) {
              batch.insert('playlist_entries', {...entry, 'playlist_id': id});
            }
            await batch.commit(noResult: true);
          }
        }
        for (final table in ['favorites', 'history']) {
          if (!sections.contains(table)) continue;
          for (final original in tables[table] as List) {
            final row = decodeRow(original as Map, table)
              ..remove(table == 'history' ? 'id' : '_unused');
            final id = mapping[row['track_id']];
            if (id == null) {
              missing++;
              continue;
            }
            row['track_id'] = id;
            final added = await txn.insert(
              table,
              row,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (added == 0) continue;
            table == 'history' ? done.plays++ : done.favorites++;
          }
        }
        if (sections.contains('favorites') &&
            extras['mix_exclusions'] is List) {
          await txn.execute(MixExclusions.table);
          for (final row in extras['mix_exclusions'] as List) {
            if (row is! Map || !_exclusions.every(row.containsKey)) continue;
            await txn.insert('mix_exclusions', {
              for (final column in _exclusions) column: row[column],
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
        if (sections.contains('playlists') &&
            extras['playlist_recipes'] is List) {
          await txn.execute(playlistNotesTable);
          for (final row in extras['playlist_recipes'] as List) {
            if (row is! Map || row['recipe'] is! String) continue;
            final id = playlistMap[row['playlist_id']];
            if (id == null) continue;
            await txn.rawInsert(
              'INSERT INTO playlist_notes(playlist_id,recipe) VALUES(?,?) ON CONFLICT(playlist_id) DO UPDATE SET recipe=COALESCE(recipe,excluded.recipe)',
              [id, row['recipe']],
            );
          }
        }
        if (sections.contains('history')) {
          done.scrobbles = await _restorePlays(txn, extras);
        }
        if (sections.contains('queue')) {
          await txn.delete('queue');
          await txn.delete('playback');
          final queue =
              (tables['queue'] as List)
                  .where((r) => mapping.containsKey(r['track_id']))
                  .toList()
                ..sort(
                  (a, b) =>
                      (a['ordinal'] as int).compareTo(b['ordinal'] as int),
                );
          for (var i = 0; i < queue.length; i++) {
            await txn.insert('queue', {
              'ordinal': i,
              'track_id': mapping[queue[i]['track_id']],
            });
          }
          final playback = tables['playback'] as List;
          if (playback.isNotEmpty && queue.isNotEmpty) {
            final row = decodeRow(playback.first as Map, 'playback');
            final index = queue.indexWhere(
              (r) => r['ordinal'] == row['current_index'],
            );
            row['current_index'] = index < 0 ? 0 : index;
            if (index < 0) row['position_ms'] = 0;
            await txn.insert('playback', row);
          }
        }
        if (changes['collections.favorites'] is List) {
          changes['collections.favorites'] = <String>{
            ...prefs.getStringList('collections.favorites') ?? <String>[],
            for (final v in changes['collections.favorites'] as List)
              if (!(v as String).startsWith('playlist:'))
                v
              else if (playlistMap.containsKey(int.tryParse(v.substring(9))))
                'playlist:${playlistMap[int.parse(v.substring(9))]}',
          }.toList();
        }
        for (final entry in changes.entries) {
          await AppData.writePreference(prefs, entry.key, entry.value);
        }
        await store.rebuildCatalogIndex(executor: txn);
        if ((await txn.rawQuery('PRAGMA foreign_key_check')).isNotEmpty) {
          throw const FormatException("Referências de backup inválidas.");
        }
      });
    } catch (_) {
      for (final entry in previous.entries) {
        if (entry.value == null) {
          await prefs.remove(entry.key);
        } else {
          await AppData.writePreference(prefs, entry.key, entry.value!);
        }
      }
      rethrow;
    }
    // Songs and playlists do not depend on the passwords: when the system
    // refuses them, the accounts only need to be connected again.
    if (sections.contains('credentials')) {
      for (final entry in secrets.entries) {
        if (oldSecrets[entry.key] == entry.value) continue;
        try {
          await vault.write(entry.key, entry.value).timeout(_vaultPatience);
        } catch (_) {
          done.lostSecrets++;
          // Asking for each one would keep the person waiting.
          if (done.lostSecrets > 2) {
            done.lostSecrets = secrets.length;
            break;
          }
        }
      }
    }
    if (sections.contains('artwork') && onArtistImage != null) {
      final pictures = extras['artist_images'];
      for (final entry
          in (pictures is Map ? pictures : const <Object?, Object?>{})
              .entries) {
        if (entry.key is! String ||
            entry.value is! String ||
            !RegExp(r'^[a-f0-9]{64}\.jpg$').hasMatch(entry.key as String)) {
          continue;
        }
        try {
          await onArtistImage(
            entry.key as String,
            base64Decode(entry.value as String),
          );
        } catch (_) {
          // One picture less; everything else is already restored.
        }
      }
    }
    done.missing = missing;
    return missing;
  }

  /// The system may ask the person to unlock the place of the passwords.
  static const _vaultPatience = Duration(seconds: 60);

  /// What an entry with a song was called in the backup.
  static final _references = Expando<Object>();

  /// Puts the songs in the places without one of playlist [id], when nothing
  /// else is different from [items].
  static Future<bool> _complete(
    Transaction txn,
    int id,
    List<Map<String, Object?>> items,
  ) async {
    final now = await txn.query(
      'playlist_entries',
      where: 'playlist_id=?',
      whereArgs: [id],
      orderBy: 'ordinal,id',
    );
    if (now.length != items.length) return false;
    final found = <int, Object>{};
    for (final (i, entry) in items.indexed) {
      final there = now[i], song = entry['track_id'];
      if (there['track_id'] != null || song == null) {
        if (there['track_id'] != song) return false;
        if (song == null &&
            there['original_reference'] != entry['original_reference']) {
          return false;
        }
        continue;
      }
      final reference = there['original_reference'];
      if (reference != _references[entry] &&
          reference != entry['original_reference']) {
        return false;
      }
      found[there['id'] as int] = song;
    }
    for (final MapEntry(:key, :value) in found.entries) {
      await txn.update(
        'playlist_entries',
        {'track_id': value, 'resolution_reason': null},
        where: 'id=?',
        whereArgs: [key],
      );
    }
    return true;
  }

  /// Where the file is, and what was read from it, stay as they are now: the
  /// backup may be from before it was moved or converted.
  static void _keepFile(
    Map<String, Object?> row,
    Map<String, Object?> current,
  ) {
    const file = [
      'driveId', 'itemId', 'sourcePath', 'fileName', 'revision', 'available',
      'format', 'duration', 'sourceProvider', 'sourceAccount', //
      'cloudTagsVersion', 'cloudCoverEmbedded',
    ];
    final now =
        jsonDecode(current['metadata'] as String? ?? '{}')
            as Map<String, dynamic>;
    final saved =
        jsonDecode(row['metadata'] as String? ?? '{}') as Map<String, dynamic>;
    for (final key in file) {
      if (now.containsKey(key)) saved[key] = now[key];
    }
    row['metadata'] = jsonEncode(saved);
    row['path'] = current['path'];
  }

  static Future<int> _restorePlays(Transaction txn, Map extras) async {
    var added = 0;
    for (final (name, table, columns) in [
      ('scrobbles', 'scrobble_archive', _plays),
      ('scrobble_ranges', 'scrobble_ranges', _ranges),
    ]) {
      final value = extras[name];
      if (value is! Map ||
          value['rows'] is! List ||
          !_equal(
            [for (final c in value['columns'] as List? ?? []) '$c'],
            columns,
          )) {
        continue;
      }
      for (final statement in ScrobbleArchive.createStatements) {
        await txn.execute(statement);
      }
      final before = table == 'scrobble_archive'
          ? (await txn.rawQuery(
                  'SELECT COUNT(*) AS n FROM $table',
                )).single['n']
                as int
          : 0;
      final rows = value['rows'] as List;
      for (var start = 0; start < rows.length; start += 2000) {
        final batch = txn.batch();
        for (final row in rows.skip(start).take(2000)) {
          if (row is! List || row.length != columns.length) {
            throw const FormatException('Registro inválido.');
          }
          // A period read further here is not made shorter.
          batch.rawInsert(
            table == 'scrobble_ranges'
                ? 'INSERT INTO scrobble_ranges(source,user,start,stop) VALUES(?,?,?,?) ON CONFLICT(source,user,start) DO UPDATE SET stop=MAX(stop,excluded.stop)'
                : 'INSERT OR IGNORE INTO $table(${columns.join(',')}) VALUES(${List.filled(columns.length, '?').join(',')})',
            row.cast<Object?>(),
          );
        }
        await batch.commit(noResult: true);
      }
      if (table == 'scrobble_archive') {
        added =
            ((await txn.rawQuery(
                      'SELECT COUNT(*) AS n FROM $table',
                    )).single['n']
                    as int) -
            before;
      }
    }
    return added;
  }

  /// Smart playlists are kept as a JSON list in the preferences.
  static List<Map<String, dynamic>> _smart(Object? value) {
    try {
      final list = value is String ? jsonDecode(value) : value;
      return [
        if (list is List)
          for (final item in list)
            if (item is Map<String, dynamic> && item['id'] is String) item,
      ];
    } catch (_) {
      return const [];
    }
  }

  static bool _equal(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The song itself, whatever file it is in.
  static const _exclusions = ['kind', 'key', 'name', 'detail', 'at'];
  static const _recipes = ['playlist_id', 'recipe'];

  /// The playlists of a backup with the songs of this library, without
  /// restoring anything.
  static Future<List<SavedPlaylist>> playlistsIn(
    LibraryStore store,
    Map<String, dynamic> archive,
  ) async {
    final tables = (archive['document'] as Map)['tables'] as Map;
    final entries = <int, List<Map>>{};
    final used = <String>{};
    for (final entry in tables['playlist_entries'] as List? ?? const []) {
      (entries[(entry as Map)['playlist_id'] as int] ??= []).add(entry);
      if (entry['track_id'] case final String id) used.add(id);
    }
    final ids = <String>{}, byIdentity = <String, List<String>>{};
    final bySong = <String, List<String>>{};
    var read = 0;
    for (final row in await store.database.query(
      'tracks',
      columns: ['id', 'title', 'artist', 'album', 'path', 'metadata'],
    )) {
      if (++read % 250 == 0) await Future<void>.delayed(Duration.zero);
      final track = store.trackFromRow(row);
      ids.add(track.id);
      (byIdentity[_identity(track)] ??= []).add(track.id);
      (bySong[_song(track)] ??= []).add(track.id);
    }
    final songs = <String, (Map, String?)>{};
    for (final row in tables['tracks'] as List? ?? const []) {
      if (!used.contains((row as Map)['id'])) continue;
      if (++read % 250 == 0) await Future<void>.delayed(Duration.zero);
      final track = store.trackFromRow({
        for (final key in ['id', 'title', 'artist', 'album', 'path', 'metadata'])
          key: row[key],
      });
      // The same choices of a whole restoration.
      final matches = byIdentity[_identity(track)] ?? const <String>[];
      songs[track.id] = (
        row,
        matches.contains(track.id)
            ? track.id
            : matches.length == 1
            ? matches.single
            : switch (bySong[_song(track)]) {
                [final only] when matches.isEmpty => only,
                _ => null,
              },
      );
    }
    return [
      for (final list in tables['playlists'] as List? ?? const [])
        if (list is Map)
          (
            name: '${list['name']}',
            places: [
              for (final entry
                  in [...?entries[list['id']]]..sort(
                    (a, b) =>
                        (a['ordinal'] as int).compareTo(b['ordinal'] as int),
                  ))
                if (songs[entry['track_id']] case (_, final String id))
                  (id: id, row: null)
                else
                  (
                    id: null,
                    row: {
                      'original_reference':
                          entry['original_reference'] ??
                          songs[entry['track_id']]?.$1['path'] ??
                          entry['track_id'] ??
                          'unresolved',
                      'reference_base': entry['reference_base'],
                      'reference_drive': entry['reference_drive'],
                      'import_title':
                          entry['import_title'] ??
                          songs[entry['track_id']]?.$1['title'],
                      'import_artist':
                          entry['import_artist'] ??
                          songs[entry['track_id']]?.$1['artist'],
                      'import_duration': entry['import_duration'],
                      'resolution_reason': 'Track not found in this library',
                    },
                  ),
            ],
          ),
    ];
  }

  static String _song(Track track) => [
    track.artist,
    track.album,
    '${track.discNumber ?? 1}',
    '${track.trackNumber ?? 0}',
    track.title,
  ].map((v) => v.trim().toLowerCase()).join('\u0000');

  static String _identity(Track track) =>
      track.itemId != null && track.driveId != null
      ? '${track.provider}|${track.provider == 'onedrive' ? track.driveId!.toLowerCase() : track.driveId}|${track.itemId}'
      : 'local|${Platform.isWindows ? track.localPath?.toLowerCase() : track.localPath}';
}

class _LimitedSink extends ByteConversionSinkBase {
  final bytes = BytesBuilder(copy: false);
  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > AppData.maxExpandedBytes) {
      throw const FormatException("Backup expandido excede 384 MB.");
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}
