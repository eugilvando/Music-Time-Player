import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;

import '../domain/track.dart';

class BrainzFailure implements Exception {
  const BrainzFailure(this.code);
  final int code;
  @override
  String toString() => 'Serviço indisponível (HTTP $code).';
}

/// A single lane per service, including cooldowns from server rate limits.
class BrainzTransport {
  BrainzTransport(
    this.client,
    this.host, {
    this.allowed,
    this.spacing = const Duration(seconds: 1),
  });
  final http.Client client;
  final String host;
  /// Minimum pause between two requests to the same service.
  final Duration spacing;
  final bool Function()? allowed;
  Future<void> _tail = Future.value();
  DateTime _next = DateTime.fromMillisecondsSinceEpoch(0);
  Future<Map<String, dynamic>> request(
    String path, {
    String? token,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool Function()? guard,
  }) async {
    final value = await requestAny(
      path,
      token: token,
      query: query,
      body: body,
      guard: guard,
    );
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Unexpected service response');
    }
    return value;
  }

  /// Any JSON value, since some endpoints answer with a list. HTTP 204 (the
  /// data is not computed yet) is returned as null.
  Future<Object?> requestAny(
    String path, {
    String? token,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    bool Function()? guard,
    Duration timeout = const Duration(seconds: 12),
  }) {
    final job = _tail.then((_) async {
      final wait = _next.difference(DateTime.now());
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (allowed != null && !allowed!() || guard != null && !guard()) {
        throw const BrainzFailure(0);
      }
      final headers = <String, String>{
        'User-Agent':
            'MusicTime/3.0 (https://github.com/eugilvando/Music-Time-Player)',
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Token $token',
        if (body != null) 'Content-Type': 'application/json',
      };
      final uri = Uri.parse('https://$host$path')
          .replace(queryParameters: query);
      try {
        final response =
            await (body == null
                    ? client.get(uri, headers: headers)
                    : client.post(
                        uri,
                        headers: headers,
                        body: jsonEncode(body),
                      ))
                .timeout(timeout);
        final seconds =
            int.tryParse(
              response.headers['x-ratelimit-reset-in'] ??
                  response.headers['retry-after'] ??
                  '',
            ) ??
            60;
        _next = DateTime.now().add(
          response.statusCode == 429 ||
                  response.headers['x-ratelimit-remaining'] == '0'
              ? Duration(seconds: seconds.clamp(1, 3600))
              : spacing,
        );
        if (response.statusCode == 204) return null;
        if (response.statusCode != 200) {
          throw BrainzFailure(response.statusCode);
        }
        // Popular artists return several megabytes; parse those off the UI.
        return response.bodyBytes.length > 256 * 1024
            ? await compute(_decodeJson, response.body)
            : jsonDecode(response.body);
      } finally {
        if (_next.isBefore(DateTime.now())) {
          _next = DateTime.now().add(spacing);
        }
      }
    });
    _tail = job.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return job;
  }
}

Object? _decodeJson(String body) => jsonDecode(body);

class ListenBrainzConnectionFailure implements Exception {
  const ListenBrainzConnectionFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

String normalizeListenBrainzToken(String value) => value
    .trim()
    .replaceFirst(RegExp(r'^Token\s+', caseSensitive: false), '')
    .replaceAll(RegExp(r'[\s\u200B-\u200D\uFEFF]'), '');

class ListenBrainzClient {
  ListenBrainzClient(this.transport, this.token);
  final BrainzTransport transport;
  final String token;
  Future<String> validate() async {
    final result = await transport.request('/1/validate-token', token: token);
    if (result['valid'] != true ||
        result['user_name'] is! String ||
        (result['user_name'] as String).isEmpty) {
      throw const ListenBrainzConnectionFailure(
        'O ListenBrainz não reconheceu este token. Copie o User token em listenbrainz.org/settings. Se acabou de criar a conta ou trocar o token, aguarde e tente novamente. Nenhum dado foi enviado.',
      );
    }
    return result['user_name'] as String;
  }

  static Map<String, dynamic> payload(
    Track track,
    DateTime? started,
    Duration duration,
  ) => {
    if (started != null)
      'listened_at': started.toUtc().millisecondsSinceEpoch ~/ 1000,
    'track_metadata': {
      'artist_name': track.artist,
      'track_name': track.title,
      if (track.album.isNotEmpty) 'release_name': track.album,
      'additional_info': {
        'submission_client': 'Music Time',
        'media_player': 'Music Time',
        if (duration > Duration.zero) 'duration_ms': duration.inMilliseconds,
      },
    },
  };
  Future<void> send(
    Map<String, dynamic> payload, {
    bool nowPlaying = false,
    bool Function()? guard,
  }) async {
    await transport.request(
      '/1/submit-listens',
      token: token,
      guard: guard,
      body: {
        'listen_type': nowPlaying ? 'playing_now' : 'single',
        'payload': [payload],
      },
    );
  }
}
