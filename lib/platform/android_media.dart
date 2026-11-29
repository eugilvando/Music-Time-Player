import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_media_session/flutter_media_session.dart' as media;
import 'package:path_provider/path_provider.dart';

import '../application/playback_diagnostics.dart';
import '../application/player_controller.dart';
import '../domain/queue_navigation.dart';
import 'media_artwork.dart';

/// Android media session: notification, lock screen and headset controls, and
/// the foreground service that keeps playback alive with the screen off.
class AndroidMedia {
  AndroidMedia(this.controller, {required this.onError});
  final PlayerController controller;
  final void Function(String) onError;
  final session = media.FlutterMediaSession();
  final _artwork = MediaArtworkFiles();
  bool _ready = false, _disposed = false, _syncing = false, _pending = false;
  String _lastState = '', _lastMetadata = '';
  Uint8List? _hashedCover;
  String _artworkHash = 'fallback';
  int _progressSecond = 0;

  Future<void> initialize() async {
    try {
      await session.activate();
      if (_disposed) return;
      session.setActionHandler(
        onPlay: () {
          if (!controller.playing) unawaited(controller.toggle());
        },
        onPause: () {
          if (controller.playing) unawaited(controller.toggle());
        },
        onSkipToNext: () => unawaited(controller.next()),
        onSkipToPrevious: () => unawaited(controller.previous()),
        onSeekTo: (position) => unawaited(controller.seek(position)),
        onShuffle: controller.toggleShuffle,
        onRepeat: controller.cycleRepeat,
      );
      _ready = true;
      controller.addListener(changed);
      controller.progress.addListener(progressChanged);
      changed();
    } catch (_) {
      PlaybackDiagnostics.shared.record('android_media_unavailable');
      onError('Os controles de mídia do Android não puderam ser ativados.');
    }
  }

  /// The system extrapolates the position, so it only needs an occasional
  /// correction (and an immediate one after a jump).
  void progressChanged() {
    final second = controller.position.inSeconds;
    if (second >= _progressSecond && second - _progressSecond < 5) return;
    _progressSecond = second;
    changed();
  }

  void changed() {
    if (_disposed || !_ready) return;
    _pending = true;
    if (!_syncing) unawaited(_drain());
  }

  Future<void> _drain() async {
    _syncing = true;
    try {
      while (_pending && !_disposed) {
        _pending = false;
        await _sync();
      }
    } catch (_) {
      PlaybackDiagnostics.shared.record('android_media_update_failed');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _sync() async {
    final track = controller.current;
    final cover = track?.cover;
    if (!identical(cover, _hashedCover)) {
      _hashedCover = cover;
      _artworkHash = cover == null
          ? 'fallback'
          : sha256.convert(cover).toString();
    }
    final state =
        '${track?.id}|$_artworkHash|${controller.playing}|${controller.buffering}|${controller.opening}|${controller.position.inSeconds}|${controller.duration.inSeconds}|${controller.shuffle}|${controller.repeat}|${controller.nextIndex}';
    if (state == _lastState) return;
    final platform = media.FlutterMediaSessionPlatform.instance;
    if (track != null) {
      final metadata =
          '${track.id}|${controller.duration.inMilliseconds}|$_artworkHash';
      if (metadata != _lastMetadata) {
        final support = await getApplicationSupportDirectory();
        final bytes =
            track.cover ??
            (await rootBundle.load(
              'assets/branding/icon.png',
            )).buffer.asUint8List();
        final artwork = await _artwork.write(support, bytes, _artworkHash);
        await platform.updateMetadata(
          media.MediaMetadata(
            title: track.title,
            artist: track.artist,
            album: track.album,
            artworkUri: Uri.file(artwork).toString(),
            duration: controller.duration,
          ),
        );
        _lastMetadata = metadata;
      }
      await platform.updateAvailableActions({
        media.MediaAction.play,
        media.MediaAction.pause,
        if (controller.nextIndex >= 0) media.MediaAction.skipToNext,
        if (controller.canGoPrevious) media.MediaAction.skipToPrevious,
        media.MediaAction.seekTo,
      });
    } else {
      await platform.updateAvailableActions({});
    }
    await platform.updatePlaybackState(
      media.PlaybackState(
        status: track == null
            ? media.PlaybackStatus.idle
            : controller.buffering || controller.opening
            ? media.PlaybackStatus.buffering
            : controller.playing
            ? media.PlaybackStatus.playing
            : media.PlaybackStatus.paused,
        position: controller.position,
        repeatMode: controller.repeat == PlaybackRepeat.track
            ? media.MediaRepeatMode.one
            : controller.repeat == PlaybackRepeat.queue
            ? media.MediaRepeatMode.all
            : media.MediaRepeatMode.none,
        shuffleModeEnabled: controller.shuffle,
      ),
    );
    // Stays on while the next track opens, so the device does not doze
    // between two tracks.
    await session.setBackgroundKeepAlive(
      controller.playing || controller.buffering || controller.opening,
    );
    _lastState = state;
  }

  void dispose() {
    _disposed = true;
    controller.removeListener(changed);
    controller.progress.removeListener(progressChanged);
    if (_ready) {
      session.clearActionHandler();
      unawaited(session.deactivate().catchError((Object _) {}));
    }
  }
}
