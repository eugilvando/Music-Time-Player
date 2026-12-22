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

/// Slider of a setting with its value on the side. The choice is saved when
/// the slider is released, so dragging never redraws the whole app; [onDrag]
/// can follow it, such as a preview beside it.
class SettingSlider extends StatefulWidget {
  const SettingSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.format,
    required this.onChanged,
    this.description,
    this.divisions,
    this.initial,
    this.onDrag,
    this.sliderKey,
  });
  final String label;
  final String? description;
  final double value, min, max;
  final int? divisions;

  /// Value of the design; when it differs, a button goes back to it.
  final double? initial;
  final String Function(double) format;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onDrag;
  final Key? sliderKey;

  @override
  State<SettingSlider> createState() => _SettingSliderState();
}

class _SettingSliderState extends State<SettingSlider> {
  double? dragging;

  @override
  void didUpdateWidget(SettingSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) dragging = null;
  }

  @override
  Widget build(BuildContext context) {
    final value = (dragging ?? widget.value)
        .clamp(widget.min, widget.max)
        .toDouble();
    final initial = widget.initial;
    final changed =
        initial != null && (widget.value - initial).abs() > .0001;
    return SettingRow(
      label: widget.label,
      description: widget.description,
      controlWidth: 340,
      control: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                tickMarkShape: SliderTickMarkShape.noTickMark,
                showValueIndicator: ShowValueIndicator.never,
              ),
              child: Slider(
                key: widget.sliderKey,
                value: value,
                min: widget.min,
                max: widget.max,
                divisions: widget.divisions,
                semanticFormatterCallback: widget.format,
                onChanged: widget.onChanged == null
                    ? null
                    : (next) {
                        setState(() => dragging = next);
                        widget.onDrag?.call(next);
                      },
                onChangeEnd: widget.onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              widget.format(value),
              textAlign: TextAlign.end,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: changed
                ? IconButton(
                    tooltip: ui(context, 'Voltar ao padrão'),
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    onPressed: widget.onChanged == null
                        ? null
                        : () => widget.onChanged!(initial),
                    icon: const MtIcon(Icons.restore, size: 18),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

/// Choices with a picture, in an even grid: every card has the same width
/// and the chosen one gets the accent ring.
class PreviewChoices extends StatelessWidget {
  const PreviewChoices({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.items,
    required this.preview,
    required this.onChanged,
    this.minWidth = 150,
    this.previewHeight = 92,
  });
  final String keyPrefix, value;
  final Map<String, String> items;
  final Widget Function(String) preview;
  final ValueChanged<String>? onChanged;
  final double minWidth, previewHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final width = box.maxWidth.isFinite ? box.maxWidth : 600.0;
      final columns = ((width + gap) / (minWidth + gap))
          .floor()
          .clamp(1, items.length);
      final side = (width - gap * (columns - 1)) / columns;
      final colors = Theme.of(context).colorScheme;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final entry in items.entries)
            SizedBox(
              // Rounded down so the row never wraps by a fraction.
              width: (side * 10).floor() / 10,
              child: Semantics(
                button: true,
                selected: entry.key == value,
                child: InkWell(
                  key: ValueKey('$keyPrefix.${entry.key}'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: onChanged == null ? null : () => onChanged!(entry.key),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: .05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        width: 2,
                        color: entry.key == value
                            ? colors.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: previewHeight,
                          width: double.infinity,
                          child: ExcludeSemantics(
                            child: IgnorePointer(child: preview(entry.key)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        UiText(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: entry.key == value
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
