import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'navigation.dart';
import 'ui_language.dart';

/// Panel shown under the search field while it is focused and empty: quick
/// jumps to the main screens, as in the design's open search.
class SearchLauncher extends StatelessWidget {
  const SearchLauncher({
    super.key,
    required this.onNavigate,
    required this.onClose,
    this.recent = const [],
    this.onRecent,
  });
  final ValueChanged<AppSection> onNavigate;
  final VoidCallback onClose;
  final List<String> recent;
  final ValueChanged<String>? onRecent;

  static const targets = [
    AppSection.library,
    AppSection.playlists,
    AppSection.insights,
    AppSection.settings,
  ];

  Widget heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
    child: UiText(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: .8,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget row(
    BuildContext context, {
    Key? key,
    required IconData icon,
    required Widget label,
    required VoidCallback onTap,
  }) => InkWell(
    key: key,
    borderRadius: BorderRadius.circular(14),
    onTap: onTap,
    child: SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SizedBox.square(
                dimension: 38,
                child: Center(child: MtIcon(icon, size: 18)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: label),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            key: const ValueKey('search.launcher'),
            color: theme.cardColor,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (recent.isNotEmpty) ...[
                    heading(context, 'Buscas recentes'),
                    for (final text in recent)
                      row(
                        context,
                        key: ValueKey('search.recent.$text'),
                        icon: Icons.history,
                        label: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        onTap: () => onRecent?.call(text),
                      ),
                    const SizedBox(height: 8),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: UiText(
                      'Ir para',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .8,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final section in targets)
                    InkWell(
                      key: ValueKey('search.launcher.${section.name}'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        onClose();
                        onNavigate(section);
                      },
                      child: SizedBox(
                        height: 56,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: SizedBox.square(
                                  dimension: 38,
                                  child: Center(
                                    child: MtIcon(section.icon, size: 18),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              UiText(
                                section.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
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
  }
}
