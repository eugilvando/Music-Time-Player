import 'dart:async';

import 'package:flutter/material.dart';

// How every page waits: nothing for a moment, so that the screen does not
// blink; then the shape of what is coming and a thin line over the window.
// What does not depend on the wait stays in its place.

/// How long a page may take before it says so.
const waitGrace = Duration(milliseconds: 300);

/// How many places are waiting for longer than [waitGrace].
final _waiting = ValueNotifier(0);

/// Something under the page is loading: shows only the line over the window.
class PageBusy extends StatefulWidget {
  const PageBusy({super.key, this.child = const SizedBox.shrink()});
  final Widget child;
  @override
  State<PageBusy> createState() => _PageBusyState();
}

class _PageBusyState extends State<PageBusy> {
  Timer? _timer;
  bool _told = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(waitGrace, () {
      _told = true;
      _waiting.value++;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    // The line cannot be built again while the page is being taken away.
    if (_told) scheduleMicrotask(() => _waiting.value--);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The line over the window while a page is loading.
class TopWaitLine extends StatelessWidget {
  const TopWaitLine({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _waiting,
    builder: (context, count, _) =>
        count > 0 ? const _Line() : const SizedBox.shrink(),
  );
}

/// The same line in a place of its own, such as over the results of a search.
class WaitLine extends StatefulWidget {
  const WaitLine({super.key, required this.active});
  final bool active;
  @override
  State<WaitLine> createState() => _WaitLineState();
}

class _WaitLineState extends State<WaitLine> {
  Timer? _timer;
  bool _shown = false;

  void _follow() {
    _timer?.cancel();
    if (!widget.active) {
      _shown = false;
    } else if (!_shown) {
      _timer = Timer(waitGrace, () {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(WaitLine old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _follow();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _shown ? const _Line() : const SizedBox.shrink();
}

class _Line extends StatelessWidget {
  const _Line();
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LinearProgressIndicator(
      // Without movement, a line that is simply there.
      value: MediaQuery.disableAnimationsOf(context) ? 1 : null,
      minHeight: 4,
      backgroundColor: Colors.transparent,
      semanticsLabel: _loading(context),
    ),
  );
}

String _loading(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'pt'
    ? 'Carregando'
    : 'Loading';

/// The shape of a page in its place, while the page is prepared.
class PageWait extends StatefulWidget {
  const PageWait({super.key, required this.shape, this.label, this.height});

  /// Lists of songs, of playlists and the history.
  const PageWait.rows({super.key, this.label, this.height})
    : shape = const _Rows();

  /// Pages with cards.
  const PageWait.cards({super.key, bool tall = true, this.label, this.height})
    : shape = tall ? const _Cards(220) : const _Cards(136);

  /// Pages with numbers and big cards.
  const PageWait.blocks({super.key, this.label, this.height})
    : shape = const _Blocks();

  final Widget shape;
  final String? label;

  /// For a place without a height of its own.
  final double? height;
  @override
  State<PageWait> createState() => _PageWaitState();
}

class _PageWaitState extends State<PageWait>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
    lowerBound: .5,
  );
  Timer? _timer;
  bool _shown = false;

  void _move() {
    if (_shown && !MediaQuery.disableAnimationsOf(context)) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 1;
    }
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer(waitGrace, () {
      if (!mounted) return;
      setState(() => _shown = true);
      _move();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageBusy(
    child: SizedBox(
      height: widget.height,
      child: !_shown
          ? const SizedBox.expand()
          : Semantics(
              label: widget.label ?? _loading(context),
              liveRegion: true,
              child: ExcludeSemantics(
                child: FadeTransition(opacity: _pulse, child: widget.shape),
              ),
            ),
    ),
  );
}

/// One piece of a shape.
class WaitBlock extends StatelessWidget {
  const WaitBlock(this.height, {super.key, this.width, this.radius = 10});
  final double height, radius;
  final double? width;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .09),
    ),
  );
}

class _Rows extends StatelessWidget {
  const _Rows();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 620;
      Widget bar(int flex, double share) => Expanded(
        flex: flex,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share,
            child: const WaitBlock(14),
          ),
        ),
      );
      return ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemExtent: 68,
        itemCount: 14,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const WaitBlock(48, width: 48, radius: 12),
              const SizedBox(width: 16),
              bar(5, .4 + (i * 7 % 5) * .1),
              if (wide) ...[
                bar(3, .4 + (i * 3 % 4) * .1),
                bar(3, .4 + (i * 5 % 4) * .1),
                const WaitBlock(14, width: 36),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Cards extends StatelessWidget {
  const _Cards(this.extent);
  final double extent;
  @override
  Widget build(BuildContext context) => GridView.builder(
    physics: const NeverScrollableScrollPhysics(),
    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 220,
      mainAxisExtent: extent,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
    ),
    itemCount: 24,
    itemBuilder: (context, _) => const WaitBlock(0, radius: 26),
  );
}

class _Blocks extends StatelessWidget {
  const _Blocks();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        const WaitBlock(170, radius: 36),
        const SizedBox(height: 20),
        Row(
          children: [
            for (var i = 0; i < (box.maxWidth >= 900 ? 4 : 2); i++) ...[
              if (i > 0) const SizedBox(width: 20),
              Expanded(
                flex: i < 2 ? 2 : 1,
                child: const WaitBlock(380, radius: 36),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
