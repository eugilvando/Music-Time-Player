import '../sources/provider_connections.dart';

/// How a service that keeps the listening history is doing.
class ScrobblerStatus {
  const ScrobblerStatus({
    required this.name,
    required this.user,
    required this.sendKey,
    required this.nowPlayingKey,
    required this.sends,
    required this.nowPlaying,
    this.waiting = 0,
    this.signIn = false,
    this.refused = 0,
    this.lastTitle = '',
    this.lastArtist = '',
    this.lastAt,
  });
  final String name, user;

  /// Preferences that turn each kind of sending on.
  final String sendKey, nowPlayingKey;
  final bool sends, nowPlaying;

  /// Plays kept to be sent, and the ones the service did not take.
  final int waiting, refused;

  /// The service asks for the account again.
  final bool signIn;

  /// The last play that arrived.
  final String lastTitle, lastArtist;
  final DateTime? lastAt;
}

bool _on(ProviderConnections p, String key) =>
    p.preferences.getBool(key) ?? false;

/// Whether some service is connected; without one there is nothing to show.
bool anyScrobbler(ProviderConnections p) =>
    p.lastfmConnected || p.lastfmStatusError || p.listenBrainz.user.isNotEmpty;

/// Whether what plays is being sent somewhere.
bool scrobbling(ProviderConnections p) =>
    p.lastfmConnected &&
        (_on(p, 'lastfm.scrobbling') || _on(p, 'lastfm.now_playing')) ||
    p.listenBrainz.user.isNotEmpty &&
        (_on(p, 'listenbrainz.scrobbling') ||
            _on(p, 'listenbrainz.now_playing'));

/// The services with an account connected, read from what was kept.
Future<List<ScrobblerStatus>> readScrobblers(ProviderConnections p) async {
  final database = p.store.database;
  Map<String, int> counted(List<Map<String, Object?>> rows) => {
    for (final row in rows) '${row['status']}': (row['total'] as num).toInt(),
  };
  final result = <ScrobblerStatus>[];
  if (p.lastfmConnected || p.lastfmStatusError) {
    final counts = counted(
      await database.rawQuery(
        'SELECT status, COUNT(*) AS total FROM scrobble_outbox GROUP BY status',
      ),
    );
    final last = await database.query(
      'scrobble_outbox',
      columns: ['title', 'artist', 'started_at'],
      where: 'status=?',
      whereArgs: ['sent'],
      orderBy: 'started_at DESC',
      limit: 1,
    );
    result.add(
      ScrobblerStatus(
        name: 'Last.fm',
        user: p.preferences.getString('lastfm.profile_user') ?? '',
        sendKey: 'lastfm.scrobbling',
        nowPlayingKey: 'lastfm.now_playing',
        sends: _on(p, 'lastfm.scrobbling'),
        nowPlaying: _on(p, 'lastfm.now_playing'),
        waiting: (counts['pending'] ?? 0) + (counts['sending'] ?? 0),
        signIn: p.lastfmStatusError || (counts['auth_required'] ?? 0) > 0,
        refused: counts['rejected'] ?? 0,
        lastTitle: '${last.firstOrNull?['title'] ?? ''}',
        lastArtist: '${last.firstOrNull?['artist'] ?? ''}',
        lastAt: DateTime.tryParse('${last.firstOrNull?['started_at'] ?? ''}'),
      ),
    );
  }
  final listenBrainz = p.listenBrainz;
  if (listenBrainz.user.isNotEmpty) {
    final account = listenBrainz.user.toLowerCase();
    final counts = counted(
      await database.rawQuery(
        'SELECT status, COUNT(*) AS total FROM listenbrainz_outbox '
        'WHERE account=? GROUP BY status',
        [account],
      ),
    );
    final last = await listenBrainz.lastSent();
    result.add(
      ScrobblerStatus(
        name: 'ListenBrainz',
        user: listenBrainz.user,
        sendKey: 'listenbrainz.scrobbling',
        nowPlayingKey: 'listenbrainz.now_playing',
        sends: _on(p, 'listenbrainz.scrobbling'),
        nowPlaying: _on(p, 'listenbrainz.now_playing'),
        waiting: (counts['pending'] ?? 0) + (counts['sending'] ?? 0),
        signIn: (counts['auth_required'] ?? 0) > 0,
        refused: counts['rejected'] ?? 0,
        lastTitle: last?.title ?? '',
        lastArtist: last?.artist ?? '',
        lastAt: last?.at,
      ),
    );
  }
  return result;
}
