/// Speed of the running synchronization and, when the size of the last one is
/// known, the time still expected. Nothing is estimated from a few files.
({int perMinute, Duration? remaining})? syncEstimate({
  required int processed,
  required int processedAtStart,
  required Duration elapsed,
  int? expected,
}) {
  final done = processed - processedAtStart;
  if (done < 20 || elapsed.inSeconds < 15) return null;
  final perMinute = done * 60000 / elapsed.inMilliseconds;
  return (
    perMinute: perMinute.round(),
    remaining: expected == null || expected <= processed
        ? null
        : Duration(seconds: ((expected - processed) * 60 / perMinute).round()),
  );
}
