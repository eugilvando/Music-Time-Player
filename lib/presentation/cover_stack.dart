import 'package:flutter/material.dart';

/// A cover with actions that appear under the mouse or with keyboard focus,
/// over a background that keeps them readable on any artwork. Without a mouse
/// they stay visible. Lasting states, such as offline, are always shown.
class CoverStack extends StatefulWidget {
  const CoverStack({
    super.key,
    required this.cover,
    required this.actions,
    this.status = const [],
  });
  final Widget cover;
  final List<(Alignment, Widget)> actions;
  final List<Widget> status;

  @override
  State<CoverStack> createState() => _CoverStackState();
}

class _CoverStackState extends State<CoverStack> {
  bool hovered = false, focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mouse = WidgetsBinding.instance.mouseTracker;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (value) => setState(() => focused = value),
        child: ListenableBuilder(
          listenable: mouse,
          builder: (context, _) {
            final shown = hovered || focused || !mouse.mouseIsConnected;
            return Stack(
              children: [
                // Hover lifts the artwork slightly instead of shading the card.
                Positioned.fill(
                  child: AnimatedScale(
                    scale: hovered ? 1.04 : 1,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: Curves.easeOut,
                    child: widget.cover,
                  ),
                ),
                ...widget.status,
                for (final (alignment, action) in widget.actions)
                  Positioned.fill(
                    child: Align(
                      alignment: alignment,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: AnimatedOpacity(
                          opacity: shown ? 1 : 0,
                          duration: const Duration(milliseconds: 120),
                          alwaysIncludeSemantics: true,
                          child: Material(
                            color: colors.surface.withValues(alpha: .86),
                            shape: const StadiumBorder(),
                            child: IconTheme.merge(
                              data: IconThemeData(color: colors.onSurface),
                              child: action,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
