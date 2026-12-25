import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// The version whose news are written here.
const newsVersion = '5.2';
const newsKey = 'news.seen';

/// Whether this version is new for someone who already used the app. A first
/// installation has nothing to compare with, so it only takes note.
Future<bool> newsPending(
  SharedPreferences preferences, {
  required bool firstUse,
}) async {
  if (preferences.getString(newsKey) == newsVersion) return false;
  if (firstUse) {
    await preferences.setString(newsKey, newsVersion);
    return false;
  }
  return true;
}

Future<void> showNews(
  BuildContext context, {
  SharedPreferences? preferences,
  required Future<void> Function() onNotes,
}) async {
  await preferences?.setString(newsKey, newsVersion);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => NewsDialog(onNotes: onNotes),
  );
}

class NewsDialog extends StatelessWidget {
  const NewsDialog({super.key, required this.onNotes});
  final Future<void> Function() onNotes;

  static const items = <(IconData, Tone, String, String, String, String)>[
    (
      Icons.folder,
      blueTone,
      'Pastas na Biblioteca',
      'Folders in the Library',
      'Abra as pastas de cada fonte, toque uma inteira ou oculte a que não quer agora.',
      'Open the folders of each source, play a whole one or hide the one you do not want now.',
    ),
    (
      Icons.auto_awesome,
      coralTone,
      'Dar um tchan',
      'Make it pop',
      'Desligado, o app usa só tons da sua cor de destaque. Em Configurações, Aparência.',
      'Turned off, the app uses only shades of your accent color. In Settings, Appearance.',
    ),
    (
      Icons.tune,
      limeTone,
      'Menu, abas e cards do seu jeito',
      'Menu, tabs and cards your way',
      'Cada um tem a sua ordem, e um não muda o outro.',
      'Each one has its own order, and one does not change the other.',
    ),
    (
      Icons.favorite,
      roseTone,
      'Favoritos no ListenBrainz',
      'Favorites on ListenBrainz',
      'Os mesmos no app e no serviço, uma vez por dia. Em Configurações, Integrações.',
      'The same in the app and in the service, once a day. In Settings, Integrations.',
    ),
  ];

  @override
  Widget build(BuildContext context) => MtDialog(
    title: Text(uiFormat(context, 'Novo na $newsVersion', 'New in $newsVersion')),
    tone: violetTone,
    scrollable: true,
    content: SizedBox(
      width: 540,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (icon, tone, pt, en, aboutPt, aboutEn) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                children: [
                  ToneIcon(icon, tone, size: 54),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          uiFormat(context, pt, en),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          uiFormat(context, aboutPt, aboutEn),
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: onNotes, child: const UiText('Todas as notas')),
      FilledButton(
        key: const ValueKey('news.continue'),
        onPressed: () => Navigator.pop(context),
        child: const UiText('Continuar'),
      ),
    ],
  );
}

/// A small mark over [child] while a new version waits.
class WaitingMark extends StatelessWidget {
  const WaitingMark({super.key, required this.waiting, required this.child});
  final ValueNotifier<bool>? waiting;
  final Widget child;
  @override
  Widget build(BuildContext context) => waiting == null
      ? child
      : ValueListenableBuilder(
    valueListenable: waiting!,
    child: child,
    builder: (context, on, child) => Badge(
      isLabelVisible: on,
      smallSize: 9,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: child,
    ),
  );
}
