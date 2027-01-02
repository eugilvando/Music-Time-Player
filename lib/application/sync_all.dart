import 'package:flutter/foundation.dart';

/// One source in the line of [SyncAll].
typedef SyncTask = ({
  String name,
  Future<void> Function() run,
  void Function() cancel,

  /// What went wrong the last time, when [run] does not throw.
  String? Function() error,

  /// Songs read until now.
  int Function() done,
  Listenable follow,
});

enum SyncEnd { news, changed, nothing, cancelled, empty }

/// Synchronizes every source, one after the other. It belongs to the app: it
/// goes on when the page is left.
class SyncAll extends ChangeNotifier {
  SyncAll({
    required this.tasks,
    required this.version,
    required this.songs,
    required this.reload,
    this.onFinished,
  });
  final Future<List<SyncTask>> Function() tasks;

  /// Another number when the library changed.
  final Future<int> Function() version;
  final int Function() songs;
  final Future<void> Function() reload;
  final Future<void> Function()? onFinished;

  static const unknown = 'Não foi possível atualizar as fontes.';
  bool running = false, cancelled = false;
  int place = 0, total = 0, added = 0;
  SyncTask? current;
  SyncEnd? end;
  List<({String name, String error})> failed = const [];
  bool _closed = false;

  void _tell() {
    if (!_closed) notifyListeners();
  }

  void cancel() {
    if (!running) return;
    cancelled = true;
    current?.cancel();
    _tell();
  }

  Future<void> start() async {
    if (running) return;
    running = true;
    cancelled = false;
    end = null;
    place = total = added = 0;
    final wrong = <({String name, String error})>[];
    failed = wrong;
    _tell();
    try {
      final before = await version(), had = songs();
      final all = await tasks();
      total = all.length;
      for (final task in all) {
        if (cancelled || _closed) break;
        place++;
        current = task;
        task.follow.addListener(_tell);
        _tell();
        String? error;
        try {
          await task.run();
          error = task.error();
        } catch (_) {
          error = task.error() ?? unknown;
        } finally {
          task.follow.removeListener(_tell);
        }
        // One that stops does not hold the others.
        if (error != null && !cancelled) {
          wrong.add((name: task.name, error: error));
        }
      }
      current = null;
      final changed = await version() != before;
      if (changed && !_closed) await reload();
      added = songs() - had;
      end = all.isEmpty
          ? SyncEnd.empty
          : cancelled
          ? SyncEnd.cancelled
          : added > 0
          ? SyncEnd.news
          : changed
          ? SyncEnd.changed
          : SyncEnd.nothing;
      if (!cancelled && wrong.isEmpty && all.isNotEmpty) {
        await onFinished?.call();
      }
    } catch (_) {
      wrong.add((name: '', error: unknown));
    } finally {
      current = null;
      running = false;
      _tell();
    }
  }

  @override
  void dispose() {
    _closed = true;
    current?.cancel();
    super.dispose();
  }
}
