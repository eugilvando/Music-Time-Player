import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'design_tokens.dart';
import 'ui_language.dart';

/// Minimize, maximize and close, as tall as the bar and against the corner of
/// the window: the pointer thrown to the corner always lands on close.
class WindowControls extends StatelessWidget {
  const WindowControls({
    super.key,
    this.divided = false,
    this.height = MtDesign.topbar,
  });

  /// The height of the bar they are in.
  final double height;

  /// A line before them, when other buttons are beside.
  final bool divided;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: SizedBox(
      height: height,
      child: Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (divided)
        Center(
          child: Container(
            key: const ValueKey('window.divider'),
            width: 1,
            height: 24,
            margin: const EdgeInsets.only(left: 12, right: 10),
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: .22),
          ),
        ),
      _WindowButton(
        name: 'minimize',
        tooltip: 'Minimizar',
        onPressed: windowManager.minimize,
      ),
      _WindowButton(
        name: 'maximize',
        tooltip: 'Maximizar/restaurar',
        onPressed: () async {
          if (await windowManager.isMaximized()) {
            await windowManager.unmaximize();
          } else {
            await windowManager.maximize();
          }
        },
      ),
      _WindowButton(
        name: 'close',
        tooltip: 'Fechar',
        width: 54,
        onPressed: windowManager.close,
      ),
    ],
      ),
    ),
  );
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.name,
    required this.tooltip,
    required this.onPressed,
    this.width = 46,
  });
  final String name, tooltip;
  final double width;
  final Future<void> Function() onPressed;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final close = widget.name == 'close';
    return Tooltip(
      message: ui(context, widget.tooltip),
      child: Semantics(
        button: true,
        label: ui(context, widget.tooltip),
        excludeSemantics: true,
        onTap: widget.onPressed,
        child: InkWell(
          key: ValueKey('window.${widget.name}'),
          onTap: widget.onPressed,
          onHover: (value) => setState(() => hovered = value),
          hoverColor: close
              ? const Color(0xffc42b1c)
              : ink.withValues(alpha: .1),
          highlightColor: Colors.transparent,
          child: SizedBox(
            width: widget.width,
            child: Center(
              child: CustomPaint(
                size: Size.square(close ? 13 : 12),
                painter: _GlyphPainter(
                  widget.name,
                  close && hovered ? Colors.white : ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The thin symbols of the system, sharp at any scale.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.name, this.color);
  final String name;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.5;
    final w = size.width, h = size.height;
    switch (name) {
      case 'minimize':
        canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), line);
      case 'maximize':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(.75, .75, w - .75, h - .75),
            const Radius.circular(2),
          ),
          line,
        );
      default:
        canvas
          ..drawLine(Offset.zero, Offset(w, h), line)
          ..drawLine(Offset(w, 0), Offset(0, h), line);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.color != color || old.name != name;
}
