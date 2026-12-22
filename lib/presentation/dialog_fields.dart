import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'cover_scope.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'vivid.dart';

// What the windows for editing are made of.

/// Brings the covers of the page that opens a window into it: a window is
/// built over the app, outside the page.
typedef CoverWrap = Widget Function(Widget child);

CoverWrap coversOf(BuildContext context) {
  final scope = context.getInheritedWidgetOfExactType<CatalogCoverScope>();
  return scope == null
      ? (child) => child
      : (child) => CatalogCoverScope(
          cache: scope.cache,
          revision: scope.revision,
          child: child,
        );
}

/// The name of a field over it.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, required this.child});
  final String text;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 6, bottom: 7),
        child: ExcludeSemantics(
          child: UiText(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      Semantics(label: ui(context, text), child: child),
    ],
  );
}

/// Space between the fields of a window.
const fieldGap = 16.0;

/// Fields side by side where there is room.
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.children, this.flex = const []});
  final List<Widget> children;
  final List<int> flex;
  @override
  Widget build(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 560
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: fieldGap,
          children: children,
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: fieldGap,
          children: [
            for (final (i, child) in children.indexed)
              Expanded(flex: i < flex.length ? flex[i] : 1, child: child),
          ],
        );
}

/// Names one by one. What is still being typed counts too.
class NamesController extends ChangeNotifier {
  NamesController(List<String> names) : _names = List.of(names);
  final List<String> _names;
  final text = TextEditingController();
  bool touched = false;

  List<String> get names => [
    ...{..._names, ..._split(text.text)},
  ];
  List<String> get kept => _names;

  static List<String> _split(String value) => value
      .split(';')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  void commit() {
    final typed = _split(text.text);
    if (typed.isEmpty) return;
    for (final name in typed) {
      if (!_names.contains(name)) _names.add(name);
    }
    touched = true;
    text.clear();
    notifyListeners();
  }

  void remove(String name) {
    _names.remove(name);
    touched = true;
    notifyListeners();
  }

  void typed() {
    touched = true;
    if (text.text.contains(';')) {
      commit();
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}

/// Artists and genres: each name is a piece that can be taken away.
class NamesField extends StatefulWidget {
  const NamesField({
    super.key,
    required this.controller,
    this.hint = 'Adicionar',
    this.short = false,
  });

  /// With little room, the place to write only opens when it is chosen.
  final bool short;
  final NamesController controller;
  final String hint;
  @override
  State<NamesField> createState() => _NamesFieldState();
}

class _NamesFieldState extends State<NamesField> {
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      // Leaving the field keeps what was typed.
      if (!focus.hasFocus) widget.controller.commit();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => GestureDetector(
        onTap: focus.requestFocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: focus.hasFocus ? colors.primary : colors.outlineVariant,
              width: focus.hasFocus ? 2 : 1,
            ),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final name in widget.controller.kept)
                _NamePiece(
                  name,
                  onRemove: () => widget.controller.remove(name),
                ),
              SizedBox(
                width:
                    widget.short &&
                        !focus.hasFocus &&
                        widget.controller.kept.isNotEmpty &&
                        widget.controller.text.text.isEmpty
                    ? 30
                    : 130,
                child: TextField(
                  controller: widget.controller.text,
                  focusNode: focus,
                  onChanged: (_) => widget.controller.typed(),
                  onSubmitted: (_) {
                    widget.controller.commit();
                    focus.requestFocus();
                  },
                  style: const TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    hintText: ui(context, widget.hint),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NamePiece extends StatelessWidget {
  const _NamePiece(this.name, {required this.onRemove});
  final String name;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.onSurface,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 14, top: 6, bottom: 6),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.surface,
                ),
              ),
            ),
          ),
          Tooltip(
            message: '${ui(context, 'Remover')} $name',
            child: InkWell(
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 9, 12, 9),
                child: MtIcon(Icons.close, size: 14, color: colors.surface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Search at the top of a list inside a window.
class DialogSearch extends StatelessWidget {
  const DialogSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: ui(context, hint),
      prefixIcon: const Padding(
        padding: EdgeInsets.only(left: 18, right: 10),
        child: MtIcon(Icons.search, size: 20),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    ),
  );
}

/// A line of a list inside a window: picture, names and what goes at the end.
class DialogLine extends StatelessWidget {
  const DialogLine({
    super.key,
    required this.picture,
    required this.title,
    this.detail,
    this.end,
    this.onTap,
    this.selected = false,
    this.round = false,
    this.pictureSize = 52,
  });
  final Widget picture;
  final String title;
  final String? detail;
  final Widget? end;
  final VoidCallback? onTap;
  final bool selected, round;
  final double pictureSize;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? colors.surfaceContainerLow : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(round ? 999 : 13),
                  child: SizedBox.square(dimension: pictureSize, child: picture),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (detail case final detail? when detail.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            detail,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (end != null) ...[const SizedBox(width: 12), end!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The circle of the chosen one in a list where only one can be.
class RadioMark extends StatelessWidget {
  const RadioMark(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: on ? colors.primary : colors.outline,
          width: on ? 7.5 : 2,
        ),
      ),
    );
  }
}

/// Two pictures and the way from one to the other.
class FromTo extends StatelessWidget {
  const FromTo({
    super.key,
    required this.from,
    required this.to,
    this.round = false,
    this.size = 112,
  });
  final Widget from;

  /// Null until it is chosen.
  final Widget? to;
  final bool round;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(round ? size : 22);
    Widget side(Widget? child, double angle) => Transform.rotate(
      angle: round ? 0 : angle,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: radius,
          color: colors.surfaceContainerLow,
          border: child == null
              ? Border.all(color: colors.outlineVariant, width: 2)
              : null,
        ),
        child:
            child ??
            Center(
              child: MtIcon(
                Icons.search,
                size: 28,
                color: colors.onSurfaceVariant,
              ),
            ),
      ),
    );
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          side(from, -.07),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: MtIcon(Icons.arrow_forward, size: 26),
          ),
          side(to, .07),
        ],
      ),
    );
  }
}

/// A number, or a short word, over what it means.
class FactTile extends StatelessWidget {
  const FactTile(this.value, this.label, this.tone, {super.key});
  final String value, label;
  final Tone tone;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tone.paper,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 13, 18, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BigNumber(value, 34, tone.ink),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, color: tone.ink),
          ),
        ],
      ),
    ),
  );
}

/// The cover of [track] with the corners of the windows.
Widget dialogCover(Track? track, double side) =>
    ToneCover(track, side, radius: side * .15);
