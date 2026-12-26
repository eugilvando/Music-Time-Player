import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';

import 'update_check.dart';

/// The Microsoft Store updates by itself what it installed.
bool get installedByStore =>
    const bool.fromEnvironment('MUSIC_TIME_STORE') ||
    Platform.isWindows &&
        Platform.resolvedExecutable.toLowerCase().contains(r'\windowsapps\');

enum UpdateStep {
  /// Nothing to say.
  none,

  /// There is a version, and nobody asked for it yet.
  offered,
  downloading,

  /// Downloaded and checked.
  ready,

  /// Waits for the app to be closed.
  scheduled,

  /// It could not be downloaded or installed; the app is as it was.
  failed,

  /// The first time open after an update.
  done,
}

/// Starts an installer; gives back how to give up on it while it waits.
typedef InstallerStart = Future<void Function()> Function(
  File file, {
  required bool reopen,
});

/// The installer waits for this app to end, so it can be started before.
Future<void Function()> startInstaller(
  File file, {
  required bool reopen,
}) async {
  final process = await Process.start(file.path, [
    '/SILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/SP-',
    '/WAITPID=$pid',
    '/REOPEN=${reopen ? 1 : 0}',
  ], mode: ProcessStartMode.detached);
  return () => Process.killPid(process.pid);
}

/// Downloads the version that [UpdateWatch] found and installs it when the
/// person asks. Nothing is installed by itself.
class AppUpdate extends ChangeNotifier {
  AppUpdate(
    this.watch, {
    required this.folder,
    this.client = http.Client.new,
    this.start = startInstaller,
  });

  final UpdateWatch watch;

  /// Where the packages stay until they are installed.
  final Future<Directory> Function() folder;
  final http.Client Function() client;
  final InstallerStart start;

  static const downloadKey = 'updates.download';
  static const installingKey = 'updates.installing';
  SharedPreferences? get _preferences => watch.preferences;

  UpdateStep step = UpdateStep.none;

  /// Whether the notice is on the screen; the state goes on without it.
  bool shown = false;
  AppRelease? _release;

  /// The one being offered or installed.
  AppRelease? get release => _release ?? watch.found;

  /// Whether the app itself can bring it. What was kept from another day is
  /// asked again before that.
  bool get canDownload =>
      release?.package != null || release != null && watch.answer == null;
  int received = 0;
  File? _file;
  String? _installed;
  bool _disposed = false;
  int _run = 0;

  int get total => release?.package?.size ?? 0;
  double get progress => total == 0 ? 0 : (received / total).clamp(0, 1);

  /// The version of the notice: the new one, or the one just installed.
  String get version => release?.version ?? _installed ?? '';
  bool get busy => step == UpdateStep.downloading;

  /// Only Windows finishes the update without the person.
  bool get installsAlone => watch.platform == 'windows';

  /// Download without asking, off at first.
  bool get downloadsAlone => _preferences?.getBool(downloadKey) ?? false;
  Future<void> setDownloadsAlone(bool value) async {
    await _preferences?.setBool(downloadKey, value);
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _go(UpdateStep next, {bool? show}) {
    step = next;
    if (show != null) shown = show;
    _changed();
  }

  /// When the app opens: tells how the last update ended.
  Future<void> restore() async {
    final waited = _preferences?.getString(installingKey);
    if (waited != null && waited.isNotEmpty) {
      await _preferences?.remove(installingKey);
      try {
        final done = compareVersions(await watch.version(), waited) >= 0;
        _installed = waited;
        _go(done ? UpdateStep.done : UpdateStep.failed, show: true);
      } catch (_) {
        // An unknown version says nothing.
      }
    }
    await _clean();
  }

  Future<void> _clean() async {
    try {
      final place = await folder();
      if (await place.exists()) await place.delete(recursive: true);
    } catch (_) {
      // In use or gone: tried again the next time.
    }
  }

  /// A version was found by itself. With [downloadsAlone] it is only told
  /// when it is ready.
  Future<void> offer(AppRelease found) async {
    if (busy || step == UpdateStep.ready || step == UpdateStep.scheduled) {
      return;
    }
    _release = found;
    if (downloadsAlone && found.package != null) {
      await download(quietly: true);
    } else {
      _go(UpdateStep.offered, show: true);
    }
  }

  void hide() {
    shown = false;
    if (step == UpdateStep.offered || step == UpdateStep.done) {
      step = UpdateStep.none;
    }
    _changed();
  }

  Future<void> download({bool quietly = false}) async {
    if (busy) return;
    final run = ++_run;
    received = 0;
    _go(UpdateStep.downloading, show: !quietly);
    try {
      // What was kept from another day has only the version and its page.
      var wanted = watch.found ?? release;
      if (wanted?.package == null) {
        await watch.check();
        if (run != _run) return;
        wanted = watch.found;
      }
      final package = wanted?.package;
      if (package == null) throw StateError('No package');
      _release = wanted;
      _changed();
      final place = await folder();
      await place.create(recursive: true);
      final file = File(path.join(place.path, package.name));
      final part = File('${file.path}.part');
      if (!await _fetch(package, part, run)) {
        await part.delete().catchError((Object _) => part);
        return;
      }
      _file = await part.rename(file.path);
      if (run != _run) return;
      _go(UpdateStep.ready, show: true);
    } catch (_) {
      if (run != _run) return;
      await _clean();
      _go(UpdateStep.failed, show: !quietly);
    }
  }

  /// False when it was given up.
  Future<bool> _fetch(UpdatePackage package, File file, int run) async {
    final connection = client();
    final sink = file.openWrite();
    try {
      final answer = await connection
          .send(
            http.Request('GET', package.address)
              ..headers['User-Agent'] = 'Music-Time',
          )
          .timeout(const Duration(seconds: 30));
      if (answer.statusCode != 200) throw StateError('Not available');
      final digest = _Sum();
      final hash = sha256.startChunkedConversion(digest);
      var told = 0;
      await for (final piece in answer.stream.timeout(
        const Duration(seconds: 60),
      )) {
        if (run != _run) return false;
        received += piece.length;
        if (received > package.size) throw StateError('Bigger than expected');
        hash.add(piece);
        sink.add(piece);
        // Enough for the eye, without building at every piece.
        if (received - told > package.size ~/ 100) {
          told = received;
          await sink.flush();
          _changed();
        }
      }
      hash.close();
      await sink.flush();
      if (run != _run) return false;
      if (received != package.size || '${digest.value}' != package.sha256) {
        throw StateError('The file is not the published one');
      }
      return true;
    } finally {
      await sink.close();
      connection.close();
    }
  }

  void cancel() {
    if (!busy) return;
    _run++;
    received = 0;
    _go(UpdateStep.none, show: false);
  }

  /// The file, checked again: it may have waited for days.
  Future<File?> prepared() async {
    final file = _file, package = release?.package;
    if (file == null || package == null) return null;
    try {
      final sum = await sha256.bind(file.openRead()).first;
      if ('$sum' == package.sha256) return file;
    } catch (_) {
      // Deleted by someone, such as an antivirus.
    }
    return null;
  }

  void fail() => _go(UpdateStep.failed, show: true);
  void whenClosed() => _go(UpdateStep.scheduled, show: true);
  void notWhenClosed() => _go(UpdateStep.ready, show: true);

  void Function()? _giveUp;

  /// Leaves the installer waiting for the app to end. False when it cannot
  /// start, and then the app goes on.
  Future<bool> begin({required bool reopen}) async {
    if (_giveUp != null) return true;
    try {
      final file = await prepared();
      if (file == null) throw StateError('No file');
      await _preferences?.setString(installingKey, version);
      _giveUp = await start(file, reopen: reopen);
      return true;
    } catch (_) {
      await _preferences?.remove(installingKey);
      _go(UpdateStep.failed, show: true);
      return false;
    }
  }

  /// The app was going to close and did not.
  Future<void> stay() async {
    final stop = _giveUp;
    if (stop == null) return;
    _giveUp = null;
    stop();
    await _preferences?.remove(installingKey);
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    super.dispose();
  }
}

class _Sum implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
