/// Last result of the reads behind each screen. A page shows it on its first
/// frame and then checks the database quietly, so opening a page again never
/// goes through a loading state for data that did not change.
class RememberedReads {
  RememberedReads({this.limit = 60});
  final int limit;
  final _values = <String, (Object? version, Object? value)>{};

  bool has(String key) => _values.containsKey(key);

  T? peek<T>(String key) {
    final value = _values[key]?.$2;
    return value is T ? value : null;
  }

  void put(String key, Object? value, {Object? version}) {
    _values.remove(key);
    _values[key] = (version, value);
    while (_values.length > limit) {
      _values.remove(_values.keys.first);
    }
  }

  /// Reads and remembers. With [version], an equal version answers from
  /// memory without touching the database.
  Future<T> read<T>(
    String key,
    Future<T> Function() load, {
    Object? version,
  }) async {
    final known = _values[key];
    if (version != null && known != null && known.$1 == version) {
      final value = known.$2;
      if (value is T) return value;
    }
    final value = await load();
    put(key, value, version: version);
    return value;
  }

  void remove(String key) => _values.remove(key);

  void clear() => _values.clear();
}
