import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/global_hotkeys.dart';
import 'design_tokens.dart';
import 'item_action_region.dart';
import 'navigation.dart';

/// The parts of the window, for F6.
enum KeyArea { page, player, menu }

/// Marks a part of the window. Tab goes through it before it leaves.
class KeyRegion extends StatefulWidget {
  const KeyRegion({super.key, required this.area, required this.child});
  final KeyArea area;
  final Widget child;
  @override
  State<KeyRegion> createState() => _KeyRegionState();
}

class _KeyRegionState extends State<KeyRegion> {
  final node = FocusNode(
    debugLabel: 'region',
    skipTraversal: true,
    canRequestFocus: false,
  );
  static final _open = <_KeyRegionState>[];

  @override
  void initState() {
    super.initState();
    _open.add(this);
  }

  @override
  void dispose() {
    _open.remove(this);
    node.dispose();
    super.dispose();
  }

  static _KeyRegionState? of(KeyArea area) =>
      _open.where((r) => r.widget.area == area).lastOrNull;

  /// The first thing that can be used, from the top.
  bool enter() {
    final window = MediaQuery.sizeOf(context);
    final top = widget.area == KeyArea.page ? _topOf(context) : 0.0;
    final nodes = [
      for (final n in node.traversalDescendants)
        if (n.context != null && n.rect.width > 1)
          if (n.rect case final rect
              when rect.bottom > top + 1 &&
                  rect.top < window.height &&
                  rect.left < window.width)
            (n, rect),
    ];
    if (nodes.isEmpty) return false;
    nodes.sort((a, b) {
      final row = (a.$2.top / 12).round().compareTo((b.$2.top / 12).round());
      return row != 0 ? row : a.$2.left.compareTo(b.$2.left);
    });
    nodes.first.$1.requestFocus();
    return true;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: node,
    skipTraversal: true,
    canRequestFocus: false,
    child: FocusTraversalGroup(child: widget.child),
  );
}

double _topOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<TopInset>()?.value ?? 0;
double _dockOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<DockInset>()?.value ?? 0;

bool _writing(BuildContext? target) =>
    target != null &&
    (target.widget is EditableText ||
        target.findAncestorStateOfType<EditableTextState>() != null);

/// The pages that have a number, in the order of the menu.
const numberedPages = [
  AppSection.home,
  AppSection.nowPlaying,
  AppSection.discover,
  AppSection.library,
  AppSection.playlists,
  AppSection.insights,
];

/// Goes around the window with the keyboard while the screen that holds it is
/// on top.
class NavigationKeys extends StatefulWidget {
  const NavigationKeys({
    super.key,
    required this.onNavigate,
    required this.child,
  });
  final ValueChanged<AppSection> onNavigate;
  final Widget child;
  @override
  State<NavigationKeys> createState() => _NavigationKeysState();
}

class _NavigationKeysState extends State<NavigationKeys> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(handle);
    super.dispose();
  }

  static const _arrows = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };
  static const _digits = [
    PhysicalKeyboardKey.digit1,
    PhysicalKeyboardKey.digit2,
    PhysicalKeyboardKey.digit3,
    PhysicalKeyboardKey.digit4,
    PhysicalKeyboardKey.digit5,
    PhysicalKeyboardKey.digit6,
  ];

  bool handle(KeyEvent event) {
    if (!mounted ||
        event is KeyUpEvent ||
        GlobalHotkeys.recording.value ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final keys = HardwareKeyboard.instance, key = event.logicalKey;
    final control = keys.isControlPressed || keys.isMetaPressed;
    final shift = keys.isShiftPressed;
    if (keys.isAltPressed) {
      final page = _digits.indexOf(event.physicalKey);
      if (page < 0 || control || shift) return false;
      if (event is KeyDownEvent) widget.onNavigate(numberedPages[page]);
      return true;
    }
    if (control) return false;
    if (key == LogicalKeyboardKey.f6) {
      if (event is KeyDownEvent) around(back: shift);
      return true;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (key == LogicalKeyboardKey.contextMenu ||
        shift && key == LogicalKeyboardKey.f10) {
      final target = focus?.context;
      return target != null &&
          !_writing(target) &&
          ItemActionRegion.open(target);
    }
    if (shift || _writing(focus?.context)) return false;
    if (_arrows.contains(key)) {
      // With nothing chosen yet, begin in the page and not in the menu.
      if (focus != null && focus is! FocusScopeNode) return false;
      return _KeyRegionState.of(KeyArea.page)?.enter() ?? false;
    }
    return switch (key) {
      LogicalKeyboardKey.pageDown => scroll((p) => p.pixels + _page(p)),
      LogicalKeyboardKey.pageUp => scroll((p) => p.pixels - _page(p)),
      LogicalKeyboardKey.home => scroll((p) => p.minScrollExtent),
      LogicalKeyboardKey.end => scroll((p) => p.maxScrollExtent),
      _ => false,
    };
  }

  /// A page less a line, without what the top bar and the player cover.
  double _page(ScrollPosition position) {
    final from = position.context.storageContext;
    return max(
      80,
      (position.viewportDimension - _topOf(from) - _dockOf(from)) * .88,
    );
  }

  void around({bool back = false}) {
    final focus = FocusManager.instance.primaryFocus;
    final now = KeyArea.values.indexWhere(
      (area) => focus?.ancestors.contains(_KeyRegionState.of(area)?.node) ?? false,
    );
    const count = 3;
    for (var step = 1; step <= count; step++) {
      final next = now < 0
          ? step - 1
          : (now + (back ? -step : step)) % count;
      if (_KeyRegionState.of(KeyArea.values[next])?.enter() ?? false) return;
    }
  }

  /// The list of the page is the one that takes most of it.
  ScrollPosition? pageList() {
    final page = _KeyRegionState.of(KeyArea.page);
    if (page == null) return null;
    ScrollPosition? found;
    var most = 0.0;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is Offstage && widget.offstage) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        final position = (element.state as ScrollableState).position;
        final box = element.renderObject;
        if (position.axis == Axis.vertical &&
            position.hasContentDimensions &&
            position.maxScrollExtent > position.minScrollExtent &&
            box is RenderBox &&
            box.hasSize) {
          final size = box.size.width * box.size.height;
          if (size > most) {
            most = size;
            found = position;
          }
        }
      }
      element.visitChildElements(visit);
    }

    page.context.visitChildElements(visit);
    return found;
  }

  bool scroll(double Function(ScrollPosition position) to) {
    final position = pageList();
    if (position == null) return false;
    final target = to(
      position,
    ).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context) ||
        // Across a whole library there is nothing to follow with the eyes.
        (target - position.pixels).abs() > position.viewportDimension * 4) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
        ),
      );
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shows where the keyboard is, over everything: a ring that is seen on any
/// color. It only appears with Tab, the arrows and F6, and goes with the mouse.
class KeyboardRing extends StatefulWidget {
  const KeyboardRing({super.key, required this.child});
  final Widget child;
  @override
  State<KeyboardRing> createState() => _KeyboardRingState();
}

class _KeyboardRingState extends State<KeyboardRing> {
  bool active = false, watching = false;
  final place = ValueNotifier<RRect?>(null);
  FocusNode? settled;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(handle);
    FocusManager.instance.addListener(moved);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(handle);
    FocusManager.instance.removeListener(moved);
    place.dispose();
    super.dispose();
  }

  bool handle(KeyEvent event) {
    final key = event.logicalKey, keys = HardwareKeyboard.instance;
    if (event is! KeyUpEvent &&
        !keys.isControlPressed &&
        !keys.isAltPressed &&
        !keys.isMetaPressed &&
        (key == LogicalKeyboardKey.tab ||
            key == LogicalKeyboardKey.f6 ||
            _NavigationKeysState._arrows.contains(key)) &&
        !active) {
      active = true;
      moved();
    }
    return false;
  }

  void rest() {
    if (!active) return;
    active = false;
    settled = null;
    place.value = null;
  }

  void moved() {
    if (!active || !mounted) return;
    // Where it is, is known after the next frame.
    WidgetsBinding.instance.scheduleFrame();
    watch();
  }

  /// Follows what has the focus while the page moves. It asks for no frame of
  /// its own: without movement nothing is done.
  void watch() {
    if (watching) return;
    watching = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      watching = false;
      if (!mounted || !active) return;
      final node = FocusManager.instance.primaryFocus;
      if (node != settled) {
        settled = node;
        uncover(node);
      }
      place.value = _ring(node);
      watch();
    });
  }

  /// Brings out what is under the top bar or under the player.
  void uncover(FocusNode? node) {
    final target = node?.context;
    if (node == null || node is FocusScopeNode || target == null) return;
    final list = Scrollable.maybeOf(target, axis: Axis.vertical);
    final box = list?.context.findRenderObject();
    if (list == null || box is! RenderBox || !box.hasSize) return;
    final view = box.localToGlobal(Offset.zero) & box.size;
    final window = MediaQuery.sizeOf(context).height;
    final top = max(view.top, _topOf(target)) + 12;
    final bottom = min(view.bottom, window - _dockOf(target)) - 12;
    final rect = node.rect, position = list.position;
    // What is taller than the room shows its beginning.
    final by = rect.top < top || rect.height > bottom - top
        ? rect.top - top
        : rect.bottom > bottom
        ? rect.bottom - bottom
        : 0.0;
    if (by == 0) return;
    position.jumpTo(
      (position.pixels + by).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  RRect? _ring(FocusNode? node) {
    final target = node?.context, own = context.findRenderObject();
    if (node == null ||
        node is FocusScopeNode ||
        target == null ||
        // Fields already have an outline of their own.
        _writing(target) ||
        own is! RenderBox) {
      return null;
    }
    final render = target.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) return null;
    var rect = node.rect;
    if (rect.isEmpty || !rect.isFinite) return null;
    double? radius;
    var depth = 0;
    target.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is InkWell) {
        radius ??= widget.borderRadius?.topLeft.x;
        if (widget.customBorder is CircleBorder ||
            widget.customBorder is StadiumBorder) {
          radius ??= rect.shortestSide / 2;
        }
      } else if (widget is Material) {
        final shape = widget.shape;
        radius ??= switch (shape) {
          RoundedRectangleBorder(:final BorderRadius borderRadius) =>
            borderRadius.topLeft.x,
          StadiumBorder() || CircleBorder() => rect.shortestSide / 2,
          _ => switch (widget.borderRadius) {
            final BorderRadius round => round.topLeft.x,
            _ => null,
          },
        };
      }
      return radius == null && depth++ < 14;
    });
    // Not over what is outside its list.
    if (Scrollable.maybeOf(target)?.context.findRenderObject()
        case final RenderBox list when list.hasSize) {
      final view = (list.localToGlobal(Offset.zero) & list.size).inflate(4);
      if (!view.overlaps(rect)) return null;
      rect = rect.intersect(view);
    }
    rect = rect.shift(-own.localToGlobal(Offset.zero));
    return RRect.fromRectAndRadius(
      rect.inflate(3),
      Radius.circular((radius ?? 12) + 3),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => rest(),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ValueListenableBuilder(
                  valueListenable: place,
                  builder: (context, ring, _) => ring == null
                      ? const SizedBox.shrink()
                      : RepaintBoundary(
                          child: CustomPaint(
                            key: const ValueKey('keyboard.ring'),
                            painter: _RingPainter(
                              ring,
                              colors.onSurface,
                              colors.surface,
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.ring, this.line, this.edge);
  final RRect ring;
  final Color line, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRRect(
        ring,
        paint
          ..color = edge
          ..strokeWidth = 6,
      )
      ..drawRRect(
        ring,
        paint
          ..color = line
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.ring != ring || old.line != line || old.edge != edge;
}
