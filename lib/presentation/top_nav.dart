import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'navigation.dart';
import 'ui_language.dart';

/// Top navigation of the 4.0 design: pill tabs, with the sections that do not
/// fit collapsed into a "More" menu. The old sidebar stays available through
/// the `classic_navigation` setting.
class TopNav extends StatelessWidget implements PreferredSizeWidget {
  const TopNav({
    super.key,
    required this.sections,
    required this.selected,
    required this.onSelect,
    this.fontSize = 14,
    this.fontFamily,
  });
  final List<AppSection> sections;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final double fontSize;
  final String? fontFamily;

  static const height = 48.0;
  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final fit = ((box.maxWidth - 24) / 132).floor().clamp(2, 12);
        var main = sections.take(fit).toList();
        var more = sections.skip(fit).toList();
        if (more.contains(selected) && main.isNotEmpty) {
          main = [...main.take(main.length - 1), selected];
          more = sections.where((s) => !main.contains(s)).toList();
        }
        Widget pill(AppSection s) {
          final on = s == selected;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Material(
              color: on ? scheme.secondaryContainer : Colors.transparent,
              shape: const StadiumBorder(),
              child: InkWell(
                key: ValueKey('navigation.${s.name}'),
                customBorder: const StadiumBorder(),
                onTap: () => onSelect(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MtIcon(
                        s.icon,
                        size: 18,
                        color: on ? scheme.onSurface : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      UiText(
                        s.label,
                        style: TextStyle(
                          fontSize: fontSize,
                          fontFamily: fontFamily,
                          fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                          color: on
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return SizedBox(
          key: const ValueKey('navigation.topnav'),
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final s in main) pill(s),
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
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MtIcon(Icons.more_horiz, size: 18),
                            const SizedBox(width: 6),
                            UiText(
                              'Mais',
                              style: TextStyle(fontSize: fontSize),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Spacer(),
                  Tooltip(
                    message: ui(context, 'Configurações'),
                    child: IconButton(
                      key: const ValueKey('navigation.settings'),
                      isSelected: selected == AppSection.settings,
                      icon: const MtIcon(Icons.settings),
                      onPressed: () => onSelect(AppSection.settings),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
