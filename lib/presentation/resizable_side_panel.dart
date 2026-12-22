import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'ui_language.dart';

class ResizableSidePanel extends StatefulWidget {
  const ResizableSidePanel({
    super.key,
    required this.settings,
    required this.preference,
    required this.defaultWidth,
    required this.maxWidth,
    required this.child,
    this.onWidth,
  });

  /// Told of the width after each change, and of 0 when it closes: what is
  /// beside the panel gives it room.
  final ValueChanged<double>? onWidth;

  final AppSettings settings;
  final String preference;
  final double defaultWidth, maxWidth;
  final Widget child;

  @override
  State<ResizableSidePanel> createState() => _ResizableSidePanelState();
}

class _ResizableSidePanelState extends State<ResizableSidePanel> {
  double? draggingWidth;
  bool near = false;
  double? told;

  void tell(double width) {
    if (told == width) return;
    told = width;
    final onWidth = widget.onWidth;
    if (onWidth == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => onWidth(width));
  }

  @override
  void dispose() {
    tell(0);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width =
        (draggingWidth ??
                widget.settings.visualNumber(
                  widget.preference,
                  widget.defaultWidth,
                ))
            .clamp(280.0, widget.maxWidth.clamp(280.0, 960.0))
            .toDouble();
    tell(width);
    return SizedBox(
      width: width,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tooltip(
            message: ui(context, 'Arraste para mudar a largura'),
            waitDuration: const Duration(milliseconds: 600),
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => near = true),
              onExit: (_) => setState(() => near = false),
              child: GestureDetector(
                key: ValueKey('${widget.preference}.resize'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) => setState(() {
                  draggingWidth = ((draggingWidth ?? width) - details.delta.dx)
                      .clamp(280.0, widget.maxWidth.clamp(280.0, 960.0))
                      .toDouble();
                }),
                onHorizontalDragEnd: (_) async {
                  await widget.settings.updateVisual(
                    widget.preference,
                    draggingWidth ?? width,
                  );
                  if (mounted) setState(() => draggingWidth = null);
                },
                onHorizontalDragCancel: () =>
                    setState(() => draggingWidth = null),
                child: SizedBox(
                  width: 16,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: near || draggingWidth != null ? 5 : 4,
                      height: near || draggingWidth != null ? 72 : 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: near || draggingWidth != null
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: .28),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}
