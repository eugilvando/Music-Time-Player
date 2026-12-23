import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../sources/microsoft_auth.dart';
import 'backup_file.dart';
import 'library_store.dart';

/// A backup kept by the app.
class KeptBackup {
  const KeptBackup(this.file, this.at, this.bytes, {required this.safety});
  final File file;
  final DateTime at;
  final int bytes;

  /// Made before a restoration or a reset, instead of by the calendar.
  final bool safety;
}

/// Backups made without asking, and the copy saved before anything that
/// replaces data. Covers, passwords and sessions stay out: covers come back
/// from the files, and secrets are only written with a password.
class AutoBackup extends ChangeNotifier {
  AutoBackup({
    required this.store,
    required this.preferences,
    required this.vault,
    this.app,
    this.canRun,
    this.now = DateTime.now,
  });
  final LibraryStore store;
  final SharedPreferences preferences;
  final SecretVault vault;
  final Future<String?> Function()? app;
  final bool Function()? canRun;
  final DateTime Function() now;

  /// Choices of this computer: they are not part of the backup itself.
  static const everyKey = 'backup.every',
      folderKey = 'backup.folder',
      keepKey = 'backup.keep',
      lastKey = 'backup.last';
  static const sections = {
    'library', 'playlists', 'favorites', 'history', 'queue', //
    'preferences', 'providers',
  };
  static const prefix = 'Music Time ', extension = '.mtbackup';
  static const safetyMark = ' (antes)';
  static const keptSafety = 3;

  bool running = false, _disposed = false;
  String? error;

  /// A backup may still be ending while the app closes.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// `off`, `day` or `week`.
  String get every => switch (preferences.getString(everyKey)) {
    'off' => 'off',
    'day' => 'day',
    _ => 'week',
  };
  int get keep => (preferences.getInt(keepKey) ?? 5).clamp(1, 30);
  DateTime? get last => DateTime.tryParse(preferences.getString(lastKey) ?? '');
  Directory get folder => Directory(
    preferences.getString(folderKey) ??
        p.join(p.dirname(store.database.path), 'backups'),
  );
  bool get customFolder => preferences.getString(folderKey) != null;

  Future<void> choose({String? every, String? folder, int? keep}) async {
    if (every != null) await preferences.setString(everyKey, every);
    if (folder != null) await preferences.setString(folderKey, folder);
    if (keep != null) await preferences.setInt(keepKey, keep);
    error = null;
    notifyListeners();
  }

  Future<void> useDataFolder() async {
    await preferences.remove(folderKey);
    notifyListeners();
  }

  bool get due {
    if (every == 'off') return false;
    final previous = last, time = now();
    // A date in the future means the clock changed: do not wait for it.
    if (previous == null || previous.isAfter(time)) return true;
    return time.difference(previous) >=
        (every == 'day' ? const Duration(hours: 24) : const Duration(days: 7));
  }

  /// Makes the backup of the period, if it is time and the app is idle.
  Future<bool> tick() async {
    if (running || !due || canRun?.call() == false) return false;
    return await make() != null;
  }

  /// Name with the date, which also sorts them.
  String _name({required bool safety}) {
    final t = now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '$prefix${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}-${two(t.minute)}-${two(t.second)}'
        '${safety ? safetyMark : ''}$extension';
  }

  /// Writes a backup now. Null when it could not, with the reason in [error].
  Future<File?> make({bool safety = false}) async {
    if (running) return null;
    running = true;
    error = null;
    notifyListeners();
    try {
      // The copy before a restoration stays with the data of the app: it must
      // not depend on another drive.
      final place = safety
          ? Directory(p.join(p.dirname(store.database.path), 'backups'))
          : folder;
      await place.create(recursive: true);
      final file = File(p.join(place.path, _name(safety: safety)));
      await BackupFile.write(
        file,
        store,
        preferences,
        vault,
        sections,
        app: await app?.call(),
      );
      if (!safety) {
        await preferences.setString(lastKey, now().toIso8601String());
      }
      await _rotate(place, safety: safety);
      return file;
    } on FormatException catch (failure) {
      error = failure.message;
    } catch (_) {
      error =
          'Não foi possível fazer o backup automático. Confira a pasta e o espaço no disco.';
    } finally {
      running = false;
      notifyListeners();
    }
    return null;
  }

  /// Only files that the app itself named are ever removed.
  static final _own = RegExp(
    r'^Music Time \d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}( \(antes\))?\.mtbackup$',
  );

  Future<List<KeptBackup>> _list(Directory place) async {
    if (!await place.exists()) return const [];
    final result = <KeptBackup>[];
    await for (final entity in place.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (entity is! File || !_own.hasMatch(name)) continue;
      final parts = RegExp(r'\d+')
          .allMatches(name)
          .map((m) => int.parse(m[0]!))
          .toList();
      result.add(
        KeptBackup(
          entity,
          DateTime(
            parts[0],
            parts[1],
            parts[2],
            parts[3],
            parts[4],
            parts[5],
          ),
          await entity.length(),
          safety: name.contains(safetyMark),
        ),
      );
    }
    return result..sort((a, b) => b.at.compareTo(a.at));
  }

  /// The ones kept, newest first.
  Future<List<KeptBackup>> kept() async {
    final data = Directory(p.join(p.dirname(store.database.path), 'backups'));
    final lists = [
      await _list(folder),
      if (!p.equals(folder.path, data.path)) await _list(data),
    ];
    return [for (final list in lists) ...list]
      ..sort((a, b) => b.at.compareTo(a.at));
  }

  Future<void> _rotate(Directory place, {required bool safety}) async {
    final same = [
      for (final backup in await _list(place))
        if (backup.safety == safety) backup,
    ];
    for (final old in same.skip(safety ? keptSafety : keep)) {
      try {
        await old.file.delete();
      } on FileSystemException {
        // In use or being uploaded: removed next time.
      }
    }
  }
}

/// Pictures chosen for artists, by file name, for a backup with covers.
Future<Map<String, String>> artistImagesFor(Directory root) async {
  final folder = Directory(p.join(root.path, 'artist-custom'));
  if (!await folder.exists()) return const {};
  final result = <String, String>{};
  var total = 0;
  await for (final entity in folder.list(followLinks: false)) {
    final name = p.basename(entity.path);
    if (entity is! File || !RegExp(r'^[a-f0-9]{64}\.jpg$').hasMatch(name)) {
      continue;
    }
    final bytes = await entity.readAsBytes();
    if ((total += bytes.length) > 48 * 1024 * 1024) break;
    result[name] = base64Encode(bytes);
  }
  return result;
}
