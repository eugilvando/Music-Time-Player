import 'package:flutter/material.dart';

import '../application/update_check.dart' show UpdateWatch;
import 'whats_new.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../settings/sidebar_layout.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'navigation.dart';
import 'text_sizes.dart';
import 'ui_language.dart';

/// Pages that stay together in the side menu, under [title] when there is one.
typedef SideGroup = ({String? title, List<AppSection> items});

/// The [visible] pages in the groups of the side menu: those the person made
/// ([groups]) or, until then, the ones it comes with. An order of the person's
/// own ([order]) is one list, without names that could contradict it.
List<SideGroup> sideGroups(
  List<AppSection> visible, {
  List<String>? groups,
  List<String>? order,
}) {
  AppSection named(String id) => visible.firstWhere((s) => s.name == id);
  final ids = [for (final s in visible) s.name];
  final made = savedNavGroups(groups);
  final result = <({String? title, List<AppSection> items})>[];
  if (made != null) {
    for (final entry in navEntries(ids, made)) {
      final items = entry.items.map(named).toList();
      final last = result.lastOrNull;
      if (entry.group == null && last != null && last.title == null) {
        last.items.addAll(items);
      } else {
        result.add((title: entry.group?.name, items: items));
      }
    }
  } else {
    final headings = sidebarHeadings(ids, saved: order);
    for (final section in visible) {
      final heading = headings[section.name];
      if (result.isEmpty || heading != null) {
        result.add((
          // What opens the menu needs no name.
          title: result.isEmpty ? null : heading,
          items: <AppSection>[],
        ));
      }
      result.last.items.add(section);
    }
  }
  // Downloads goes with the library, as in the top menu.
  if (!visible.contains(AppSection.downloads)) {
    for (final beside in const [AppSection.history, AppSection.library]) {
      final group = result.where((g) => g.items.contains(beside)).firstOrNull;
      if (group == null) continue;
      group.items.insert(
        group.items.indexOf(beside) + 1,
        AppSection.downloads,
      );
      break;
    }
  }
  return result;
}

/// The side menu: a card with the pages, open with their names or only with
/// their icons. Settings and the button that changes it stay at the foot.
class SideNav extends StatelessWidget {
  const SideNav({
    super.key,
    required this.groups,
    required this.selected,
    required this.onSelect,
    required this.onHome,
    this.onCollapse,
    this.compact = false,
    this.fontSize = 14,
    this.fontFamily,
  });
  final List<SideGroup> groups;
  final AppSection selected;
  final ValueChanged<AppSection> onSelect;
  final VoidCallback onHome;

  /// Null where it only opens and closes, as over a narrow window.
  final VoidCallback? onCollapse;
  final bool compact;
  final double fontSize;
  final String? fontFamily;

  static const width = 240.0, compactWidth = 72.0, margin = 12.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget row({
      Key? key,
      required IconData icon,
      required String label,
      String? tip,
      required VoidCallback onTap,
      bool on = false,
      bool soft = false,
      ValueNotifier<bool>? mark,
    }) {
      final color = on
          ? scheme.onPrimary
          : soft
          ? scheme.onSurfaceVariant
          : scheme.onSurface;
      final body = Semantics(
        selected: on,
        button: true,
        label: compact ? ui(context, tip ?? label) : null,
        child: Material(
          color: on ? scheme.primary : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: compact
                  ? Center(
                      child: WaitingMark(
                        waiting: mark,
                        child: MtIcon(icon, size: 21, color: color),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          WaitingMark(
                            waiting: mark,
                            child: MtIcon(icon, size: 20, color: color),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: UiText(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              // The menu has its own size in Settings.
                              textScaler: TextSizes.system(context),
                              style: TextStyle(
                                fontSize: fontSize,
                                fontFamily: fontFamily,
                                fontWeight: on
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      );
      final message = tip ?? (compact ? label : null);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: message == null
            ? body
            : Tooltip(
                message: ui(context, message),
                excludeFromSemantics: true,
                child: body,
              ),
      );
    }

    Widget line(double inset) => Padding(
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 8),
      child: Divider(height: 1, color: scheme.outlineVariant),
    );

    return Material(
      color: Theme.of(context).cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(32),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 11 : 12, 12, compact ? 11 : 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('navigation.brand'),
              borderRadius: BorderRadius.circular(20),
              onTap: onHome,
              child: SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: compact
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  children: [
                    if (!compact) const SizedBox(width: 10),
                    SvgPicture.asset(
                      'assets/branding/icon.svg',
                      height: 34,
                      width: 34,
                      semanticsLabel: compact ? 'Music Time' : null,
                      excludeFromSemantics: !compact,
                    ),
                    if (!compact) ...[
                      const SizedBox(width: 10),
                      const Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Music Time',
                            style: TextStyle(
                              fontFamily: MtDesign.brandFont,
                              fontSize: 20,
                              letterSpacing: -.8,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(
                key: const ValueKey('navigation.sidebar'),
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final (i, group) in groups.indexed) ...[
                    if (i > 0 && (compact || group.title == null))
                      line(compact ? 10 : 16),
                    if (group.title case final title? when !compact)
                      Padding(
                        key: ValueKey('navigation.group.$title'),
                        padding: EdgeInsets.fromLTRB(16, i == 0 ? 4 : 14, 12, 5),
                        child: Semantics(
                          header: true,
                          child: UiText(
                            title,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    for (final section in group.items)
                      row(
                        key: ValueKey('navigation.${section.name}'),
                        icon: section.icon,
                        label: section.label,
                        on: section == selected,
                        onTap: () => onSelect(section),
                      ),
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 7),
            KeyedSubtree(
              key: const ValueKey('navigation.settings.footer'),
              child: row(
                key: const ValueKey('navigation.settings'),
                icon: AppSection.settings.icon,
                label: AppSection.settings.label,
                on: selected == AppSection.settings,
                mark: UpdateWatch.waiting,
                onTap: () => onSelect(AppSection.settings),
              ),
            ),
            if (onCollapse case final collapse?)
              row(
                key: const ValueKey('navigation.collapse'),
                icon: compact ? Icons.chevron_right : Icons.chevron_left,
                label: 'Recolher',
                tip: compact
                    ? 'Expandir barra lateral'
                    : 'Recolher barra lateral',
                soft: true,
                onTap: collapse,
              ),
          ],
        ),
      ),
    );
  }
}
