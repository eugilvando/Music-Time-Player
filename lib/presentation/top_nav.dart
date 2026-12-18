import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'navigation.dart';
import 'ui_language.dart';

/// Top navigation of the 4.0 design: pill tabs, with the sections that do not
/// fit collapsed into a "More" menu. The old sidebar stays available through
/// the `classic_navigation` setting.
class TopNav extends StatelessWidget {
  const TopNav({
    super.key,
    required this.sections,
    required this.selected,
    required this.onSelect,
    this.fontSize = 14,
    this.fontFamily,
    this.maxWidth = 900,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final double fontSize;
  final String? fontFamily;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = maxWidth;
    // Each tab takes about 132 px; the rest goes into "More".
    final fit = ((width - 80) / 132).floor().clamp(2, 12);
    var main = sections.take(fit).toList();
    var more = sections.skip(fit).toList();
    if (more.contains(selected) && main.isNotEmpty) {
      main = [...main.take(main.length - 1), selected];
      more = sections.where((s) => !main.contains(s)).toList();
    }
    final compact = width < 760;
    Widget pill(AppSection s) {
      final on = s == selected;
      final color = on ? scheme.onPrimary : scheme.onSurfaceVariant;
      return Material(
        color: on ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('navigation.${s.name}'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => onSelect(s),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MtIcon(s.icon, size: 18, color: color),
                  if (!compact || on) ...[
                    const SizedBox(width: 8),
                    UiText(
                      s.label,
                      style: TextStyle(
                        fontSize: fontSize,
                        fontFamily: fontFamily,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      key: const ValueKey('navigation.topnav'),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in main) ...[pill(s), const SizedBox(width: 2)],
            if (more.isNotEmpty)
              PopupMenuButton<AppSection>(
                key: const ValueKey('navigation.more'),
                tooltip: ui(context, 'Mais'),
                onSelected: onSelect,
                itemBuilder: (_) => [
                  for (final s in more)
                    PopupMenuItem(
                      value: s,
                      child: Row(
                        children: [
                          MtIcon(s.icon, size: 18),
                          const SizedBox(width: 12),
                          UiText(s.label),
                        ],
                      ),
                    ),
                ],
                child: SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MtIcon(
                          Icons.more_horiz,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        if (!compact) ...[
                          const SizedBox(width: 6),
                          UiText(
                            'Mais',
                            style: TextStyle(
                              fontSize: fontSize,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
