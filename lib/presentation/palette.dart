import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../settings/app_settings.dart';
import 'design_tokens.dart';

/// Which part of a colored card takes a color.
enum Shade { paper, ink, ghost }

/// The colors of the cards. Each card has its own color ("Dar um tchan" /
/// "Make it pop"), or, with it off, one of nine tones of the accent: the
/// accent itself, three light and five dark.
///
/// Neighbors keep apart by light and dark. The dark tones start from the
/// most vivid one over which the light letters still have 4.8:1.
class Palette {
  Palette._(Color accent) {
    const ink = mtInk, light = Color(0xfffbf8f2);
    Color mix(Color a, Color b, double k) => Color.lerp(a, b, k)!;
    Color c(double k) => mix(light, accent, k);
    Color e(double k) => mix(ink, accent, k);
    final glow = mix(Colors.white, accent, .1);
    var k = .8;
    while (k > .2 && contrastRatio(e(k), glow) < 4.8) {
      k -= .02;
    }
    final own = onAccentColor(accent);
    _tones = {
      'a': (accent, own, mix(accent, own, .14)),
      'v': (e(k * .7), glow, e(k * .92)),
      'y': (c(.34), ink, c(.54)),
      't': (e(k * .42), glow, e(k * .64)),
      'r': (c(.17), ink, c(.34)),
      'b': (e(k), glow, mix(e(k), accent, .5)),
      'l': (c(.5), ink, c(.7)),
      'u': (e(k * .85), glow, mix(e(k * .85), accent, .4)),
      'c': (e(k * .28), glow, e(k * .48)),
      // Over a dark card: light marks that tell one from the other.
      'w': (mix(accent, Colors.white, .3), ink, accent),
      'm': (c(.7), ink, c(.5)),
    };
  }

  late final Map<String, (Color, Color, Color)> _tones;
  static Palette? _shared;
  static int? _accent;

  /// Whether each card has a color of its own.
  static bool get colorful => _shared == null;

  /// Follows [accent]; null brings the own colors back. Says if it changed.
  static bool follow(Color? accent) {
    if (_accent == accent?.toARGB32()) return false;
    _accent = accent?.toARGB32();
    _shared = accent == null ? null : Palette._(accent);
    return true;
  }

  static const _family = <int, String>{
    0xffff5b4a: 'a',
    0xff5b3fc4: 'v',
    0xfff2c14e: 'y',
    0xff1f7a6d: 't',
    0xffffb3d1: 'r',
    0xff214e9c: 'b',
    0xffb7e07a: 'l',
    0xff8a2f5e: 'u',
    0xff7a3e12: 'c',
    0xff8c2a2a: 'u',
    // Discover.
    0xffb7a2ff: 'l',
    0xff7fd1c7: 'r',
    0xffffb3a8: 'a',
    0xffb23a78: 'b',
    0xffffd2a1: 'r',
    0xff2c6e8f: 't',
    0xff1f6b60: 't',
    0xff8a4513: 'c',
    0xff3c2a78: 't',
    0xff1f5f63: 'b',
    0xff245a34: 'v',
    // Marks over a dark card.
    0xffff8b7a: 'w',
    0xffff8273: 'w',
    0xffffa294: 'w',
    0xffc9b6ff: 'l',
    0xff7fd1c4: 'm',
    0xff53c2ae: 'm',
  };

  /// The accent and four cards, in tones of [mono] or each in its color.
  static List<Color> sample(Color? mono, Color accent) {
    final tones = mono == null ? null : Palette._(mono)._tones;
    return [
      accent,
      for (final (name, own) in const [
        ('v', Color(0xff5b3fc4)),
        ('y', Color(0xfff2c14e)),
        ('t', Color(0xff1f7a6d)),
        ('r', Color(0xffffb3d1)),
      ])
        tones?[name]!.$1 ?? own,
    ];
  }

  /// [own] as it is now: itself, or its tone of the accent. [paper] is the
  /// color of the card, which chooses the tone.
  static Color of(Color own, Color paper, Shade shade) {
    final shared = _shared;
    if (shared == null) return own;
    final tone = shared._tones[_family[paper.toARGB32()]];
    if (tone == null) return own;
    return switch (shade) {
      Shade.paper => tone.$1,
      Shade.ink => tone.$2,
      Shade.ghost => tone.$3,
    };
  }
}

/// A color used by itself, outside a card.
Color vividColor(Color own) => Palette.of(own, own, Shade.paper);

/// Keeps [Palette] with the choices of the person. The colors of the cards
/// are constants that do not depend on the theme, so when they change
/// everything on the screen is drawn again.
class PaletteScope extends StatefulWidget {
  const PaletteScope({super.key, required this.settings, required this.child});
  final AppSettings settings;
  final Widget child;

  static const preference = 'make_it_pop';
  static bool colorful(AppSettings settings) =>
      settings.visualBool(preference, fallback: true);

  /// The accent the tones come from; null with one color for each card.
  static Color? accentOf(AppSettings settings) =>
      colorful(settings) ? null : Color(settings.effectiveAccent);

  @override
  State<PaletteScope> createState() => _PaletteScopeState();
}

class _PaletteScopeState extends State<PaletteScope> {
  @override
  void initState() {
    super.initState();
    Palette.follow(PaletteScope.accentOf(widget.settings));
    widget.settings.addListener(changed);
  }

  @override
  void didUpdateWidget(PaletteScope old) {
    super.didUpdateWidget(old);
    if (old.settings == widget.settings) return;
    old.settings.removeListener(changed);
    widget.settings.addListener(changed);
    changed();
  }

  @override
  void dispose() {
    widget.settings.removeListener(changed);
    super.dispose();
  }

  void changed() {
    if (!Palette.follow(PaletteScope.accentOf(widget.settings))) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => redraw());
    } else {
      redraw();
    }
  }

  void redraw() {
    if (!mounted) return;
    void visit(Element element) {
      element.markNeedsBuild();
      if (element is RenderObjectElement) element.renderObject.markNeedsPaint();
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
