import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const publicRepository = 'https://github.com/eugilvando/Music-Time-Player';

/// The notes of every version, in one page.
const allNotes = '$publicRepository/blob/main/CHANGELOG.md';

/// Stable, platform-specific packages only; never offer source-only releases.
class AppRelease {
  const AppRelease(this.version, this.page, {this.package, this.notes = ''});
  final String version;
  final Uri page;

  /// What this system installs. Null when it has no published checksum: then
  /// only the page can be opened.
  final UpdatePackage? package;

  /// The text of the release, as it was published.
  final String notes;

  /// What changed, one line for each, without the marks of the text.
  List<String> get changes => [
    for (final line in notes.split('\n'))
      if (line.startsWith('- '))
        line.substring(2).replaceAll(RegExp(r'[*`]'), '').trim(),
  ];
}

/// The file of a version for one system.
class UpdatePackage {
  const UpdatePackage(this.name, this.address, this.size, this.sha256);
  final String name, sha256;
  final Uri address;
  final int size;

  /// Only a file of this repository, with a known size and checksum.
  static UpdatePackage? of(Object? asset) {
    if (asset is! Map) return null;
    final name = asset['name'], size = asset['size'];
    final sum = asset['digest'], link = asset['browser_download_url'];
    if (name is! String || size is! int || sum is! String || link is! String) {
      return null;
    }
    final address = Uri.tryParse(link);
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*$').hasMatch(name) ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(sum) ||
        size <= 0 ||
        size > 500 * 1024 * 1024 ||
        address == null ||
        address.scheme != 'https' ||
        address.host != 'github.com' ||
        !address.path.startsWith(
          '/eugilvando/Music-Time-Player/releases/download/',
        )) {
      return null;
    }
    return UpdatePackage(name, address, size, sum.substring(7));
  }
}

List<int>? versionParts(String value) {
  final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:\+\d+)?(?:-ubuntu)?$')
      .firstMatch(value);
  return match == null
      ? null
      : [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
}

int compareVersions(String a, String b) {
  final left = versionParts(a), right = versionParts(b);
  if (left == null || right == null) throw const FormatException('Version');
  for (var i = 0; i < 3; i++) {
    final result = left[i].compareTo(right[i]);
    if (result != 0) return result;
  }
  return 0;
}

AppRelease? selectRelease(List<dynamic> releases, String platform) {
  AppRelease? best;
  for (final item in releases) {
    if (item is! Map || item['draft'] != false || item['prerelease'] != false) {
      continue;
    }
    final tag = item['tag_name'];
    if (tag is! String || versionParts(tag) == null) continue;
    final assets = item['assets'];
    if (assets is! List) continue;
    final fitting = assets.cast<Object?>().where((asset) {
          if (asset is! Map || asset['state'] != 'uploaded') return false;
          final name = asset['name'];
          if (name is! String) return false;
          return switch (platform) {
            'windows' => RegExp(
              r'^MusicTime-Setup-[\d.]+\.exe$',
            ).hasMatch(name),
            'linux' =>
              name.endsWith('_amd64.deb') || name.endsWith('.AppImage'),
            'macos' => RegExp(
              r'^MusicTime-[\d.]+-macos-preview\.zip$',
            ).hasMatch(name),
            _ => false,
          };
        }).toList();
    if (fitting.isEmpty) continue;
    final page = Uri.tryParse(
      item['html_url'] is String ? item['html_url'] : '',
    );
    if (page == null ||
        page.scheme != 'https' ||
        page.host != 'github.com' ||
        !page.path.startsWith('/eugilvando/Music-Time-Player/releases/tag/')) {
      continue;
    }
    if (best == null || compareVersions(tag, best.version) > 0) {
      best = AppRelease(
        tag.replaceFirst(RegExp(r'^v'), '').replaceFirst('-ubuntu', ''),
        page,
        // On Linux the package of the system, and not the portable one.
        package: UpdatePackage.of(
          fitting.firstWhere(
            (asset) => '${(asset as Map)['name']}'.endsWith('.deb'),
            orElse: () => fitting.first,
          ),
        ),
        notes: item['body'] is String ? item['body'] as String : '',
      );
    }
  }
  return best;
}

Future<AppRelease?> checkForUpdate(
  String platform, {
  http.Client? client,
}) async {
  final connection = client ?? http.Client();
  try {
    final response = await connection
        .get(
          Uri.https(
            'api.github.com',
            '/repos/eugilvando/Music-Time-Player/releases',
            {'per_page': '100'},
          ),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'Music-Time',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200 ||
        response.bodyBytes.length > 4 * 1024 * 1024) {
      throw StateError('Release service unavailable');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) throw const FormatException('Releases');
    return selectRelease(data, platform);
  } finally {
    if (client == null) connection.close();
  }
}

enum UpdateAnswer { newer, latest, none, failed }

/// Asks from time to time whether there is a new version. It only tells:
/// [AppUpdate] downloads and installs it when the person asks.
class UpdateWatch extends ChangeNotifier {
  UpdateWatch(
    this.preferences, {
    required this.platform,
    required this.version,
    this.search = checkForUpdate,
    this.now = DateTime.now,
  });

  /// Null keeps everything in memory only.
  final SharedPreferences? preferences;
  final String platform;

  /// The installed version.
  final Future<String> Function() version;
  final Future<AppRelease?> Function(String platform) search;
  final DateTime Function() now;

  static const periods = {
    // Once each time the app opens.
    'open': Duration.zero,
    'day': Duration(days: 1),
    'week': Duration(days: 7),
    'month': Duration(days: 30),
  };
  static const periodKey = 'updates.period';
  static const lastKey = 'updates.last';
  static const toldKey = 'updates.told';
  static const foundKey = 'updates.found';

  /// Whether a version waits to be installed, for the mark over Settings.
  static final waiting = ValueNotifier(false);

  final _memory = <String, Object>{};
  Object? _get(String key) => preferences?.get(key) ?? _memory[key];
  Future<void> _set(String key, Object value) async {
    _memory[key] = value;
    switch (value) {
      case final int number:
        await preferences?.setInt(key, number);
      case final String text:
        await preferences?.setString(key, text);
    }
  }

  bool checking = false, _disposed = false, _asked = false;

  /// What the last check of this session, automatic or not, answered.
  UpdateAnswer? answer;
  AppRelease? found;

  String get period {
    final value = _get(periodKey);
    return value == 'never' || periods.containsKey(value)
        ? value! as String
        : 'week';
  }

  Future<void> setPeriod(String value) async {
    if (value != 'never' && !periods.containsKey(value)) return;
    await _set(periodKey, value);
    _changed();
  }

  DateTime? get last {
    final value = _get(lastKey);
    return value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
  }

  /// The period passed. A clock that went back does not stop the checks.
  bool get due {
    final every = periods[period], before = last;
    if (every == null) return false;
    if (period == 'open') return !_asked;
    if (before == null) return true;
    final passed = now().difference(before);
    return passed.isNegative || passed >= every;
  }

  void _changed() {
    if (_disposed) return;
    waiting.value = found != null && period != 'never';
    notifyListeners();
  }

  /// Recovers the version found before, unless it is already installed.
  Future<void> restore() async {
    final value = _get(foundKey);
    if (value is! String || !value.contains(' ')) return;
    final cut = value.indexOf(' ');
    final name = value.substring(0, cut);
    final page = Uri.tryParse(value.substring(cut + 1));
    try {
      if (page != null && compareVersions(name, await version()) > 0) {
        found = AppRelease(name, page);
      }
    } catch (_) {
      // An unknown version is not newer than any other.
    }
    _changed();
  }

  /// When the period passed. Returns the version to announce, once for each.
  Future<AppRelease?> automatic({bool offline = false}) async {
    if (offline || checking || !due) return null;
    await check();
    final release = found;
    if (answer != UpdateAnswer.newer ||
        release == null ||
        _get(toldKey) == release.version) {
      return null;
    }
    return release;
  }

  /// The person knows about [release]: it is not announced again.
  Future<void> told(AppRelease release) => _set(toldKey, release.version);

  Future<void> check() async {
    if (checking) return;
    checking = true;
    _asked = true;
    answer = null;
    _changed();
    try {
      final installed = await version();
      final release = await search(platform);
      if (release == null) {
        answer = UpdateAnswer.none;
        found = null;
      } else if (compareVersions(release.version, installed) > 0) {
        answer = UpdateAnswer.newer;
        found = release;
      } else {
        answer = UpdateAnswer.latest;
        found = null;
      }
      await _set(
        foundKey,
        found == null ? '' : '${found!.version} ${found!.page}',
      );
      await _set(lastKey, now().millisecondsSinceEpoch);
    } catch (_) {
      // Tried again later; what was found before is still true.
      answer = UpdateAnswer.failed;
    } finally {
      checking = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
