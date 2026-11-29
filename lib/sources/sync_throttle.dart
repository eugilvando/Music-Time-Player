/// Pause and concurrency shared by every worker of one synchronization.
class SyncThrottle {
  SyncThrottle({this.cancelled, this.initial = 6, this.maximum = 8})
    : workers = initial;
  final bool Function()? cancelled;
  final int initial, maximum;

  /// Parallel reads suggested for the next batch.
  int workers;
  DateTime _until = DateTime.fromMillisecondsSinceEpoch(0);
  bool _paused = false;

  /// Delays every worker and lowers the parallelism.
  void pause(Duration delay) {
    final bounded = delay > const Duration(minutes: 2)
        ? const Duration(minutes: 2)
        : delay;
    final until = DateTime.now().add(bounded);
    if (until.isAfter(_until)) _until = until;
    if (!_paused) workers = workers > 3 ? workers - 2 : 2;
    _paused = true;
  }

  /// Called after a batch: parallelism recovers while the server accepts it.
  void batchDone() {
    if (!_paused && workers < maximum) workers++;
    _paused = false;
  }

  Future<void> ready() async {
    while (cancelled?.call() != true) {
      final remaining = _until.difference(DateTime.now());
      if (remaining <= Duration.zero) return;
      await Future<void>.delayed(
        remaining < const Duration(milliseconds: 250)
            ? remaining
            : const Duration(milliseconds: 250),
      );
    }
  }
}
