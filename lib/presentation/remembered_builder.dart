import 'package:flutter/widgets.dart';

import '../persistence/remembered_reads.dart';

/// Shows the last known result at once and updates it quietly. Unlike a
/// FutureBuilder with the read in `build`, it reads when the page opens and
/// when [version] changes, not on every rebuild.
class RememberedBuilder<T> extends StatefulWidget {
  const RememberedBuilder({
    super.key,
    required this.reads,
    required this.name,
    required this.load,
    required this.builder,
    this.version,
  });
  final RememberedReads reads;
  final String name;
  final Future<T> Function() load;
  final Object? version;

  /// The value is null until the first read finishes, or when it fails.
  final Widget Function(BuildContext context, T? value) builder;

  @override
  State<RememberedBuilder<T>> createState() => _RememberedBuilderState<T>();
}

class _RememberedBuilderState<T> extends State<RememberedBuilder<T>> {
  T? value;
  int request = 0;

  @override
  void initState() {
    super.initState();
    value = widget.reads.peek<T>(widget.name);
    read();
  }

  @override
  void didUpdateWidget(RememberedBuilder<T> old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) value = widget.reads.peek<T>(widget.name);
    if (old.name != widget.name || old.version != widget.version) read();
  }

  Future<void> read() async {
    final ticket = ++request;
    try {
      final next = await widget.reads.read<T>(
        widget.name,
        widget.load,
        version: widget.version,
      );
      if (!mounted || ticket != request || identical(next, value)) return;
      setState(() => value = next);
    } catch (_) {
      // The last known value stays on screen.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, value);
}
