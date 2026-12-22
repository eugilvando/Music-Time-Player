import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/global_hotkeys.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';

/// Ctrl, or ⌘ on macOS, held while an item is clicked.
bool get selectionClick => defaultTargetPlatform == TargetPlatform.macOS
    ? HardwareKeyboard.instance.isMetaPressed
    : HardwareKeyboard.instance.isControlPressed;

/// Ctrl+A selects everything of the page and Esc lets go of it. Text fields
/// keep both keys.
class SelectionKeys extends StatefulWidget {
  const SelectionKeys({
    super.key,
    required this.onSelectAll,
    required this.onClear,
    required this.child,
  });

  /// False when there is nothing to select here.
  final bool Function() onSelectAll;

  /// False when nothing was selected, so Esc keeps its other uses.
  final bool Function() onClear;
  final Widget child;

  @override
  State<SelectionKeys> createState() => _SelectionKeysState();
}

class _SelectionKeysState extends State<SelectionKeys> {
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

  bool handle(KeyEvent event) {
    final key = event.logicalKey;
    if (event is! KeyDownEvent ||
        key != LogicalKeyboardKey.keyA && key != LogicalKeyboardKey.escape ||
        !mounted ||
        GlobalHotkeys.recording.value ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus != null &&
        (focus.widget is EditableText ||
            focus.findAncestorStateOfType<EditableTextState>() != null)) {
      return false;
    }
    if (key == LogicalKeyboardKey.escape) return widget.onClear();
    return selectionClick &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        widget.onSelectAll();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// An item that can be selected. While [active], a click anywhere on it
/// selects it instead of opening it.
class SelectableItem extends StatelessWidget {
  const SelectableItem({
    super.key,
    required this.active,
    required this.selected,
    required this.onToggle,
    required this.child,
    this.radius = 16,
    this.outset = 0,
  });
  final bool active, selected;
  final VoidCallback onToggle;
  final Widget child;
  final double radius;

  /// Room between the item and its outline, for items without a margin of
  /// their own: a caption under a cover would touch the line.
  final double outset;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Always the same tree, so the covers are not loaded again.
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        child,
        if (active)
          Positioned.fill(
            left: -outset,
            top: -outset,
            right: -outset,
            bottom: -outset,
            child: Semantics(
              checked: selected,
              child: Material(
                color: selected
                    ? colors.primary.withValues(alpha: .14)
                    : Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius),
                  side: selected
                      ? BorderSide(color: colors.primary, width: 2)
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onToggle,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: EdgeInsets.all(6 + outset),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? colors.surface : colors.outline,
                            width: 2,
                          ),
                        ),
                        child: SizedBox.square(
                          dimension: 24,
                          child: selected
                              ? MtIcon(
                                  Icons.check_circle,
                                  size: 24,
                                  color: colors.primary,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// "3 álbuns selecionados". [kind] is one of `song`, `album`, `artist`,
/// `playlist` or anything else for a plain item.
String selectionLabel(BuildContext context, int count, String kind) {
  final (one, many, en) = switch (kind) {
    'song' => ('música selecionada', 'músicas selecionadas', 'song'),
    'album' => ('álbum selecionado', 'álbuns selecionados', 'album'),
    'artist' => ('artista selecionado', 'artistas selecionados', 'artist'),
    'playlist' => ('playlist selecionada', 'playlists selecionadas', 'playlist'),
    _ => ('item selecionado', 'itens selecionados', 'item'),
  };
  return uiFormat(
    context,
    '$count ${count == 1 ? one : many}',
    '$count $en${count == 1 ? '' : 's'} selected',
  );
}

typedef SelectionAction = ({
  String id,
  IconData icon,
  String label,
  VoidCallback onPressed,
});

/// Floats over the end of the page, above the player, with what can be done
/// with the selected items.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.label,
    required this.actions,
    required this.onClear,
    this.menu,
  });
  final String label;
  final List<SelectionAction> actions;
  final Widget? menu;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 860;
        return Material(
          key: const ValueKey('selection.bar'),
          color: colors.surfaceContainerHigh,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const ValueKey('selection.clear'),
                  tooltip: ui(context, 'Limpar seleção'),
                  onPressed: onClear,
                  icon: const MtIcon(Icons.close, size: 20),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      label,
                      key: const ValueKey('selection.count'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                for (final action in actions)
                  if (wide)
                    TextButton.icon(
                      key: ValueKey('selection.${action.id}'),
                      onPressed: action.onPressed,
                      icon: MtIcon(action.icon, size: 18),
                      label: UiText(action.label),
                    )
                  else
                    IconButton(
                      key: ValueKey('selection.${action.id}'),
                      tooltip: ui(context, action.label),
                      onPressed: action.onPressed,
                      icon: MtIcon(action.icon, size: 20),
                    ),
                ?menu,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A page with a [SelectionBar] over it while something is selected.
class SelectionPage extends StatelessWidget {
  const SelectionPage({super.key, required this.child, this.bar});
  final Widget child;
  final Widget? bar;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      if (bar != null)
        Positioned(
          left: 24,
          right: 24,
          bottom: DockInset.of(context) + 16,
          child: Center(child: bar),
        ),
    ],
  );
}
