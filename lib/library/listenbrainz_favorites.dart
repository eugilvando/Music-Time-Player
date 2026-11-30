import '../domain/track.dart';
import '../infrastructure/brainz.dart';
import '../infrastructure/lastfm.dart';
import '../persistence/library_store.dart';
import 'catalog.dart';

/// Optional delivery of new favorites as ListenBrainz "loved" feedback, and
/// reading them back. Removing a favorite in the app changes nothing remotely.
class ListenBrainzFavorites {
  ListenBrainzFavorites(
    this.store,
    this.transport, {
    required this.account,
    required this.token,
    required this.enabled,
    required this.online,
    required this.changed,
  });
  final LibraryStore store;
  final BrainzTransport transport;
  final String Function() account;
  final Future<String?> Function() token;
  final bool Function() enabled, online;
  final void Function() changed;
  String status = '';
  Future<void>? _ready, _job;

  Future<void> initialize() => _ready ??= store.database.execute(
    'CREATE TABLE IF NOT EXISTS listenbrainz_feedback_outbox('
    'account TEXT NOT NULL,track_id TEXT NOT NULL,artist TEXT NOT NULL,title TEXT NOT NULL,'
    'album TEXT NOT NULL,status TEXT NOT NULL,next_attempt INTEGER NOT NULL DEFAULT 0,'
    'PRIMARY KEY(account,track_id))',
  );

  Future<void> enqueue(Iterable<Track> tracks) async {
    // Reading the token also waits for the saved connection to load.
    if (!enabled() || await token() == null) return;
    final user = account().toLowerCase();
    if (user.isEmpty) return;
    await initialize();
    await store.database.transaction((txn) async {
      for (final track in tracks) {
        if (!track.hasScrobbleMetadata) continue;
        await txn.rawInsert(
          'INSERT OR IGNORE INTO listenbrainz_feedback_outbox(account,track_id,artist,title,album,status) VALUES(?,?,?,?,?,?)',
          [
            user,
            track.id,
            track.artist,
            track.title,
            track.album,
            'pending',
          ],
        );
        // Favoriting again retries an earlier failure; sent ones stay sent.
        await txn.update(
          'listenbrainz_feedback_outbox',
          {'status': 'pending', 'next_attempt': 0},
          where: "account=? AND track_id=? AND status!='sent'",
          whereArgs: [user, track.id],
        );
      }
    });
  }

  /// A new token may deliver what the previous one could not.
  Future<void> reconnected() async {
    await initialize();
    await store.database.update(
      'listenbrainz_feedback_outbox',
      {'status': 'pending', 'next_attempt': 0},
      where: "status='auth_required'",
    );
  }

  Future<Map<String, int>> counts() async {
    await initialize();
    final rows = await store.database.rawQuery(
      'SELECT status, COUNT(*) AS total FROM listenbrainz_feedback_outbox WHERE account=? GROUP BY status',
      [account().toLowerCase()],
    );
    return {
      for (final row in rows) row['status'] as String: row['total'] as int,
    };
  }

  Future<void> flush() =>
      _job ??= _flush().whenComplete(() => _job = null);

  bool _allowed(String user, String value) =>
      enabled() && online() && account().toLowerCase() == user && value != '';

  Future<void> _flush() async {
    try {
      if (!enabled() || !online()) return;
      final value = await token();
      final user = account().toLowerCase();
      if (value == null || user.isEmpty) return;
      await initialize();
      final rows = await store.database.query(
        'listenbrainz_feedback_outbox',
        where: "account=? AND status='pending' AND next_attempt<=?",
        whereArgs: [user, DateTime.now().millisecondsSinceEpoch],
        orderBy: 'rowid',
        limit: 10,
      );
      if (rows.isEmpty) return;
      for (final row in rows) {
        if (!_allowed(user, value)) break;
        Future<void> mark(String state, {int delay = 0}) async {
          await store.database.update(
            'listenbrainz_feedback_outbox',
            {
              'status': state,
              'next_attempt': DateTime.now()
                  .add(Duration(seconds: delay))
                  .millisecondsSinceEpoch,
            },
            where: 'account=? AND track_id=?',
            whereArgs: [user, row['track_id']],
          );
        }

        try {
          final id = await _identify(row, user, value);
          if (id == null) {
            await mark('unmatched');
            status = 'Uma faixa favorita não foi identificada no ListenBrainz.';
            continue;
          }
          await transport.request(
            '/1/feedback/recording-feedback',
            token: value,
            body: {'recording_mbid': id, 'score': 1},
            guard: () => _allowed(user, value),
          );
          await mark('sent');
          status = 'Favoritos enviados ao ListenBrainz.';
        } on BrainzFailure catch (error) {
          if (error.code == 401 || error.code == 403) {
            await mark('auth_required');
            status = 'Reconecte o ListenBrainz.';
            break;
          }
          if (error.code == 0 || error.code == 429 || error.code >= 500) {
            await mark('pending', delay: 300);
            status = 'Envio de favoritos adiado.';
            break;
          }
          await mark('rejected');
          status = 'ListenBrainz recusou um favorito (${error.code}).';
        } catch (_) {
          // Sending the same feedback twice is harmless, so try again later.
          await mark('pending', delay: 300);
          status = 'Envio de favoritos adiado.';
          break;
        }
      }
      changed();
    } catch (_) {
      status = 'Fila de favoritos indisponível. Tente novamente.';
      changed();
    }
  }

  /// The recording of a library track, accepted only when the service answers
  /// with the same title and artist.
  Future<String?> _identify(
    Map<String, Object?> row,
    String user,
    String value,
  ) async {
    final artist = row['artist'] as String, title = row['title'] as String;
    final album = row['album'] as String;
    final result = await transport.request(
      '/1/metadata/lookup/',
      token: value,
      query: {
        'artist_name': artist,
        'recording_name': title,
        if (album.isNotEmpty) 'release_name': album,
      },
      guard: () => _allowed(user, value),
    );
    final id = result['recording_mbid'];
    final foundTitle = result['recording_name'],
        foundArtist = result['artist_credit_name'];
    if (id is! String || foundTitle is! String || foundArtist is! String) {
      return null;
    }
    final mine = matchKey(artist), theirs = matchKey(foundArtist);
    final sameArtist =
        mine == theirs || mine.startsWith(theirs) || theirs.startsWith(mine);
    return matchKey(foundTitle) == matchKey(title) && sameArtist ? id : null;
  }

  /// Loved tracks of the connected account, newest first.
  Future<List<LastFmTrack>> loved({int limit = 5000}) async {
    final value = await token();
    final user = account().trim();
    if (value == null || user.isEmpty) throw const BrainzFailure(401);
    final result = <LastFmTrack>[];
    var offset = 0;
    while (offset < limit) {
      final body = await transport.request(
        '/1/feedback/user/${Uri.encodeComponent(user)}/get-feedback',
        token: value,
        query: {
          'score': '1',
          'metadata': 'true',
          'count': '100',
          'offset': '$offset',
        },
        guard: online,
      );
      final rows = body['feedback'];
      if (rows is! List) throw const FormatException('Invalid feedback');
      for (final row in rows.whereType<Map>()) {
        final data = row['track_metadata'];
        if (data is! Map) continue;
        final title = data['track_name'], artist = data['artist_name'];
        if (title is String && artist is String) {
          result.add(
            LastFmTrack(title, artist, '${data['release_name'] ?? ''}', null),
          );
        }
      }
      offset += rows.length;
      final total = body['total_count'];
      if (rows.isEmpty || total is int && offset >= total) break;
    }
    return result;
  }
}
