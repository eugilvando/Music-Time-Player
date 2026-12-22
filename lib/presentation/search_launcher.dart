import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    AppSection.discover,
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

/// Search icon of the top bar. Ctrl+F (Command+F on macOS) opens it too.
class SearchButton extends StatefulWidget {
  const SearchButton({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<SearchButton> createState() => _SearchButtonState();
}

class _SearchButtonState extends State<SearchButton> {
  bool shortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final modifier = defaultTargetPlatform == TargetPlatform.macOS
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyF ||
        !modifier ||
        !mounted ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    widget.onOpen();
    return true;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(shortcut);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(shortcut);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    key: const ValueKey('navigation.search'),
    tooltip: '${ui(context, 'Buscar')} (Ctrl F)',
    onPressed: widget.onOpen,
    style: IconButton.styleFrom(
      backgroundColor: Theme.of(context).cardColor,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      minimumSize: const Size(44, 44),
    ),
    icon: const MtIcon(Icons.search),
  );
}

/// The search as a modal, as in the design: field on top, recent searches
/// and shortcuts while it is empty, results while typing.
class SearchDialog extends StatefulWidget {
  const SearchDialog({
    super.key,
    required this.recent,
    required this.results,
    required this.onNavigate,
    required this.onSubmitted,
  });
  final List<String> recent;
  final Widget Function(String query) results;
  final ValueChanged<AppSection> onNavigate;
  final ValueChanged<String> onSubmitted;
  @override
  State<SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<SearchDialog> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = controller.text;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: theme.cardColor,
                elevation: 12,
                shadowColor: const Color(0x3316140f),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      const SizedBox(width: 20),
                      const MtIcon(Icons.search),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('search.dialog.field'),
                          controller: controller,
                          autofocus: true,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: ui(
                              context,
                              'Buscar músicas, artistas, álbuns e playlists',
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: widget.onSubmitted,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            child: Text(
                              'Esc',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Flexible(
                child: query.trim().isEmpty
                    ? SingleChildScrollView(
                        child: SearchLauncher(
                          recent: widget.recent,
                          onRecent: (text) => setState(() {
                            controller.text = text;
                            controller.selection = TextSelection.collapsed(
                              offset: text.length,
                            );
                          }),
                          onClose: () => Navigator.pop(context),
                          onNavigate: widget.onNavigate,
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: widget.results(query),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
