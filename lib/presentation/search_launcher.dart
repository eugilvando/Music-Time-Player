import 'package:flutter/material.dart';

import 'design_icon.dart';
import 'design_tokens.dart';
import 'navigation.dart';
import 'ui_language.dart';

/// Panel shown under the search field while it is focused and empty: quick
/// jumps to the main screens, as in the design's open search.
class SearchLauncher extends StatelessWidget {
  const SearchLauncher({super.key, required this.onNavigate, required this.onClose});
  final ValueChanged<AppSection> onNavigate;
  final VoidCallback onClose;

  static const targets = [
    AppSection.library,
    AppSection.playlists,
    AppSection.insights,
    AppSection.settings,
  ];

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
