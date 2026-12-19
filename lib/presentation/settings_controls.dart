import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'rounded_select.dart';
import 'ui_language.dart';

/// One settings line of the 4.0 design: label and description on the left,
/// the control on the right. Narrow panels stack the control below.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.control,
    this.description,
    this.controlWidth,
  });
  final String label;
  final String? description;
  final Widget control;

  /// Fixed control width; null keeps the control's own width.
  final double? controlWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          UiText(
            label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: UiText(
                description!,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      );
      if (box.maxWidth < 480) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              text,
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: control),
            ],
          ),
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              if (controlWidth != null)
                SizedBox(width: controlWidth, child: control)
              else
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: control,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Pill dropdown of the design, without a floating label.
class MtSelect<T> extends StatelessWidget {
  const MtSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.translate = true,
    this.itemStyle,
  });
  final T value;
  final Map<T, String> items;
  final ValueChanged<T>? onChanged;
  final bool translate;

  /// Optional per-item style, such as a font preview.
  final TextStyle? Function(T)? itemStyle;

  @override
  Widget build(BuildContext context) => RoundedSelect(
    child: DropdownButton<T>(
      value: items.containsKey(value) ? value : items.keys.first,
      isExpanded: true,
      borderRadius: BorderRadius.circular(16),
      icon: const MtIcon(Icons.expand_more, size: 20),
      items: [
        for (final entry in items.entries)
          DropdownMenuItem(
            value: entry.key,
            child: translate
                ? UiText(
                    entry.value,
                    maxLines: 1,
                    style: itemStyle?.call(entry.key),
                  )
                : Text(
                    entry.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: itemStyle?.call(entry.key),
                  ),
          ),
      ],
      onChanged: onChanged == null
          ? null
          : (value) {
              if (value != null) onChanged!(value);
            },
    ),
  );
}

/// − value + stepper used for durations and percentages.
class MtStepper extends StatelessWidget {
  const MtStepper({
    super.key,
    required this.label,
    required this.onMinus,
    required this.onPlus,
    this.keyPrefix,
  });
  final String label;
  final VoidCallback? onMinus, onPlus;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget button(IconData icon, VoidCallback? onTap, String name, String tip) =>
        SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
            key: keyPrefix == null ? null : ValueKey('$keyPrefix.$name'),
            tooltip: ui(context, tip),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: colors.surfaceContainerLow,
            ),
            iconSize: 18,
            onPressed: onTap,
            icon: MtIcon(icon),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(Icons.remove, onMinus, 'minus', 'Diminuir'),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72),
          child: Text(
            label,
            key: keyPrefix == null ? null : ValueKey('$keyPrefix.value'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        button(Icons.add, onPlus, 'plus', 'Aumentar'),
      ],
    );
  }
}

/// Row of round colour swatches; the chosen one gets an ink ring.
class AccentSwatches extends StatelessWidget {
  const AccentSwatches({
    super.key,
    required this.colors,
    required this.selected,
    required this.onSelected,
  });
  final Map<int, String> colors;
  final int selected;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Opacity(
      opacity: onSelected == null ? .45 : 1,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final entry in colors.entries)
            Tooltip(
              message: ui(context, entry.value),
              child: Semantics(
                button: true,
                selected: entry.key == selected,
                label: ui(context, entry.value),
                child: InkWell(
                  key: ValueKey('accent.${entry.key.toRadixString(16)}'),
                  customBorder: const CircleBorder(),
                  onTap: onSelected == null
                      ? null
                      : () => onSelected!(entry.key),
                  child: Container(
                    width: 38,
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 2,
                        color: entry.key == selected
                            ? ink
                            : Colors.transparent,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(entry.key),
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
