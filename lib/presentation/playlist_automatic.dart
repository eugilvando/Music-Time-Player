import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/smart_playlist.dart';
import '../persistence/library_store.dart';
import '../settings/app_settings.dart';
import 'auto_playlists.dart';
import 'design_icon.dart';
import 'playlist_generate.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// What came of the window of automatic playlists.
sealed class AutomaticChoice {
  const AutomaticChoice();
}

/// The person wants rules of their own.
class AutomaticRules extends AutomaticChoice {
  const AutomaticRules();
}

/// Kept by the app or, with an [id], an ordinary playlist with the songs of
/// today.
class AutomaticSaved extends AutomaticChoice {
  const AutomaticSaved([this.id]);
  final int? id;
}

const _ways = [
  ('auto.most_played', 'As 50 mais ouvidas', Icons.bar_chart, coralTone),
  ('auto.recent', 'Os últimos 30 dias', Icons.calendar_month, violetTone),
  ('auto.favorites', 'Em ordem aleatória', Icons.favorite, roseTone),
  ('auto.forgotten', 'Sem tocar há 6 meses', Icons.history, tealTone),
  ('auto.never_played', 'Ainda sem reprodução', Icons.bedtime_outlined, blueTone),
];

Future<AutomaticChoice?> showAutomaticPlaylist(
  BuildContext context, {
  required AppSettings settings,
  required LibraryStore store,
  required List<Track> tracks,
}) async {
  final choice = await showDialog<(SmartPlaylist?, bool)>(
    context: context,
    builder: (_) => const _AutomaticDialog(),
  );
  if (choice == null || !context.mounted) return null;
  final (playlist, live) = choice;
  if (playlist == null) return const AutomaticRules();
  if (live) {
    final lists = loadSmartPlaylists(settings);
    if (!lists.any((p) => p.id == playlist.id)) {
      await settings.persist(
        autoPlaylistsKey,
        SmartPlaylist.encode([...lists, playlist]),
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        Notice(
          content: Text(
            uiFormat(
              context,
              '${playlist.name} está nas playlists automáticas.',
              '${ui(context, playlist.name)} is in the automatic playlists.',
            ),
          ),
        ),
      );
    }
    return const AutomaticSaved();
  }
  final songs = playlist.evaluate(
    tracks: tracks,
    favorites: await store.favoriteIds(),
    stats: await store.listeningStats(),
    now: DateTime.now(),
  );
  if (!context.mounted) return null;
  if (songs.isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      Notice(
        content: const UiText('Nenhuma música disponível para esta escolha.'),
      ),
    );
    return null;
  }
  final id = await savePlaylist(context, store, ui(context, playlist.name), [
    for (final song in songs) song.id,
  ]);
  return id == null ? null : AutomaticSaved(id);
}

class _AutomaticDialog extends StatefulWidget {
  const _AutomaticDialog();
  @override
  State<_AutomaticDialog> createState() => _AutomaticDialogState();
}

class _AutomaticDialogState extends State<_AutomaticDialog> {
  String chosen = _ways.first.$1;
  bool live = true;

  SmartPlaylist? get playlist =>
      defaultSmartPlaylists.where((p) => p.id == chosen).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.sizeOf(context).width < 620 ? 2 : 3;
    final own = playlist == null;
    return MtDialog(
      tone: amberTone,
      scrollable: true,
      title: const UiText('Playlist automática'),
      content: SizedBox(
        width: 760,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 6; i += columns)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: SizedBox(
                  height: 124 * letterGrowth(context),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var n = i; n < i + columns; n++) ...[
                        if (n > i) const SizedBox(width: 14),
                        Expanded(
                          child: n < _ways.length
                              ? card(
                                  _ways[n].$1,
                                  defaultSmartPlaylists
                                      .firstWhere((p) => p.id == _ways[n].$1)
                                      .name,
                                  _ways[n].$2,
                                  _ways[n].$3,
                                  _ways[n].$4,
                                )
                              : card(
                                  'own',
                                  'Regras próprias',
                                  'Gênero, ano, reproduções e mais',
                                  Icons.tune,
                                  nightTone(context),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            SettingSwitch(
              label: 'Atualizar sozinha',
              description:
                  'Desligado, vira uma playlist comum com as músicas de hoje.',
              value: live || own,
              onChanged: own ? null : (value) => setState(() => live = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        FilledButton.icon(
          key: const ValueKey('automatic.create'),
          onPressed: () => Navigator.pop(context, (playlist, live)),
          icon: MtIcon(own ? Icons.tune : Icons.playlist_add, size: 18),
          label: Text(
            own
                ? ui(context, 'Definir regras')
                : '${ui(context, 'Criar')} ${ui(context, playlist!.name)}',
          ),
        ),
      ],
    );
  }

  Widget card(
    String id,
    String title,
    String detail,
    IconData icon,
    Tone tone,
  ) => Semantics(
    button: true,
    selected: chosen == id,
    child: Material(
      color: tone.paper,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: chosen == id
            ? BorderSide(
                color: Theme.of(context).colorScheme.onSurface,
                width: 3,
              )
            : BorderSide.none,
      ),
      child: InkWell(
        key: ValueKey('automatic.$id'),
        onTap: () => setState(() => chosen = id),
        child: Stack(
          children: [
            Positioned(
              right: 16,
              top: 14,
              child: MtIcon(icon, size: 22, color: tone.ink),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 13,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(18, color: tone.ink),
                  ),
                  const SizedBox(height: 4),
                  UiText(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: tone.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
