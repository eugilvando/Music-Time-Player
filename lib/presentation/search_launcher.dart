import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design_icon.dart';
import 'design_tokens.dart';
import 'navigation.dart';
import 'ui_language.dart';
import 'vivid.dart';

/// Shown while the search is empty: what was searched before and a card for
/// each of the main pages.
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

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('search.launcher'),
    padding: dockPadding(context, const EdgeInsets.fromLTRB(24, 8, 24, 24)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (recent.isNotEmpty) ...[
          SectionTitle(ui(context, 'Buscas recentes'), top: 20, bottom: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final text in recent)
                ActionChip(
                  key: ValueKey('search.recent.$text'),
                  avatar: const MtIcon(Icons.history, size: 16),
                  label: Text(text),
                  labelStyle: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: const StadiumBorder(),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  backgroundColor: Theme.of(context).cardColor,
                  onPressed: () => onRecent?.call(text),
                ),
            ],
          ),
        ],
        SectionTitle(
          ui(context, 'Ir para'),
          top: recent.isEmpty ? 20 : 44,
          bottom: 16,
        ),
        EvenGrid(
          least: 220,
          most: 5,
          row: 168,
          full: true,
          children: [
            for (final (i, section) in targets.indexed)
              VividCard(
                key: ValueKey('search.launcher.${section.name}'),
                tone: toneAt(context, i),
                onTap: () {
                  onClose();
                  onNavigate(section);
                },
                art: [
                  Positioned(
                    right: -14,
                    bottom: -18,
                    child: MtIcon(
                      section.icon,
                      size: 112,
                      color: toneAt(context, i).ghost,
                    ),
                  ),
                ],
                children: [
                  Positioned(
                    left: 24,
                    top: 24,
                    right: 24,
                    child: CardHeading(
                      ui(context, section.label),
                      tone: toneAt(context, i),
                      size: 26,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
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

/// The search over the whole page: a big field on top, what was searched
/// before while it is empty and the results while typing.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.recent,
    required this.results,
    required this.onNavigate,
    required this.onSubmitted,
    required this.onClose,
  });
  final List<String> recent;
  final Widget Function(String query) results;
  final ValueChanged<AppSection> onNavigate;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClose;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final controller = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurface;
    final query = controller.text;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Material(
              color: theme.cardColor,
              shape: StadiumBorder(side: BorderSide(color: ink, width: 2)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  narrow ? 20 : 32,
                  narrow ? 6 : 18,
                  narrow ? 8 : 20,
                  narrow ? 6 : 18,
                ),
                child: Row(
                  children: [
                    MtIcon(Icons.search, size: narrow ? 22 : 28, color: ink),
                    SizedBox(width: narrow ? 12 : 20),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('search.dialog.field'),
                        controller: controller,
                        focusNode: focus,
                        autofocus: true,
                        style: displayStyle(
                          narrow ? 20 : 32,
                          color: ink,
                          height: 1.2,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintMaxLines: 1,
                          hintStyle: displayStyle(
                            narrow ? 20 : 32,
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.2,
                          ),
                          hintText: ui(
                            context,
                            narrow
                                ? 'Buscar'
                                : 'Buscar músicas, artistas, álbuns e playlists',
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                        onSubmitted: widget.onSubmitted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filled(
                      key: const ValueKey('search.close'),
                      tooltip: '${ui(context, 'Fechar')} (Esc)',
                      style: IconButton.styleFrom(
                        backgroundColor: ink,
                        foregroundColor: theme.colorScheme.surface,
                        minimumSize: Size.square(narrow ? 40 : 48),
                      ),
                      onPressed: widget.onClose,
                      icon: MtIcon(
                        Icons.close,
                        size: 20,
                        color: theme.colorScheme.surface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: query.trim().isEmpty
                ? SearchLauncher(
                    recent: widget.recent,
                    onRecent: (text) {
                      setState(() {
                        controller.text = text;
                        controller.selection = TextSelection.collapsed(
                          offset: text.length,
                        );
                      });
                      focus.requestFocus();
                    },
                    onClose: widget.onClose,
                    onNavigate: widget.onNavigate,
                  )
                : widget.results(query),
          ),
        ],
      ),
    );
  }
}
