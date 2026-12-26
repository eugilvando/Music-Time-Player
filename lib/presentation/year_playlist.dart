import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../library/year_review.dart';
import '../persistence/library_store.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'playlist_generate.dart' show savePlaylist;
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// Makes a playlist of the year. Gives back its name when it was created.
class YearPlaylistDialog extends StatefulWidget {
  const YearPlaylistDialog({
    super.key,
    required this.review,
    required this.byId,
    required this.store,
  });
  final YearReview review;
  final Map<String, Track> byId;
  final LibraryStore store;
  @override
  State<YearPlaylistDialog> createState() => _YearPlaylistDialogState();
}

class _YearPlaylistDialogState extends State<YearPlaylistDialog> {
  final name = TextEditingController();
  String kind = 'top';
  int size = 50;
  bool busy = false, failed = false, named = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (named) return;
    named = true;
    name.text = uiFormat(
      context,
      'Meu ${widget.review.year}',
      'My ${widget.review.year}',
    );
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  List<Track> songs(String kind) => [
    for (final id in yearPlaylist(widget.review, kind, size))
      ?widget.byId[id],
  ];

  Future<void> create() async {
    final text = name.text.trim();
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final id = await savePlaylist(context, widget.store, text, [
        for (final track in songs(kind)) track.id,
      ]);
      if (!mounted) return;
      if (id == null) {
        // The name exists and nothing was decided.
        setState(() => busy = false);
      } else {
        Navigator.pop(context, text);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
        });
      }
    }
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );

  Widget choice(
    String key,
    Tone tone,
    IconData icon,
    String title,
    String detail,
  ) {
    final colors = Theme.of(context).colorScheme;
    final on = key == kind, ink = on ? tone.ink : colors.onSurface;
    final any = songs(key).isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: any ? 1 : .45,
        child: Semantics(
          selected: on,
          child: Material(
            color: on ? tone.paper : Colors.transparent,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(
                color: on ? tone.paper : colors.outlineVariant,
              ),
            ),
            child: InkWell(
              key: ValueKey('year.playlist.$key'),
              onTap: any ? () => setState(() => kind = key) : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 20, 14),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: on ? tone.ink : tone.paper,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: 48,
                        child: Center(
                          child: MtIcon(
                            icon,
                            size: 23,
                            color: on ? tone.paper : tone.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            detail,
                            style: TextStyle(fontSize: 13.5, color: ink),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String t(String pt, String en) => uiFormat(context, pt, en);
    final colors = Theme.of(context).colorScheme;
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= 900;
    final chosen = songs(kind);
    final months = songs('months').length;
    final total = chosen.fold(Duration.zero, (sum, x) => sum + x.duration);
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading(t('Nome', 'Name')),
        TextField(
          key: const ValueKey('year.playlist.name'),
          controller: name,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 16,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(26)),
          ),
        ),
        const SizedBox(height: 24),
        heading(t('O que entra', 'What goes in')),
        choice(
          'top',
          accentTone(context),
          Icons.favorite,
          t('Mais ouvidas', 'Most played'),
          t('As que mais tocaram no ano', 'What played the most in the year'),
        ),
        choice(
          'discoveries',
          limeTone,
          Icons.explore,
          t('Descobertas', 'Discoveries'),
          t('A melhor de cada artista novo', 'The best of each new artist'),
        ),
        choice(
          'months',
          violetTone,
          Icons.calendar_month,
          t('Uma de cada mês', 'One for each month'),
          t(
            months == 1 ? '1 música' : '$months músicas, na ordem dos meses',
            months == 1 ? '1 song' : '$months songs, in the order of the months',
          ),
        ),
        if (kind != 'months') ...[
          const SizedBox(height: 14),
          heading(t('Quantas', 'How many')),
          MtSegments<int>(
            keyPrefix: 'year.playlist.size',
            value: size,
            items: const {25: '25', 50: '50', 100: '100'},
            onChanged: (value) => setState(() => size = value),
          ),
        ],
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              t(
                'Não foi possível criar a playlist.',
                'Could not create the playlist.',
              ),
              style: TextStyle(color: colors.error),
            ),
          ),
      ],
    );
    final height = math.max(220.0, math.min(480.0, screen.height - 300));
    final list = SizedBox(
      height: wide ? height : 260,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${t(chosen.length == 1 ? '1 música' : '${chosen.length} músicas', chosen.length == 1 ? '1 song' : '${chosen.length} songs')} · ${minutesOf(context, total)}',
                    key: const ValueKey('year.playlist.total'),
                    style: TextStyle(
                      fontSize: 13.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                itemExtent: 60 * letterGrowth(context),
                itemCount: chosen.length,
                itemBuilder: (context, i) => Row(
                  children: [
                    ToneCover(chosen[i], 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chosen[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            chosen[i].artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return MtDialog(
      tone: violetTone,
      title: Text(t('Criar playlist do ano', 'Create playlist of the year')),
      content: SizedBox(
        width: 860,
        child: SingleChildScrollView(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: options),
                    const SizedBox(width: 40),
                    Expanded(child: list),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [options, const SizedBox(height: 20), list],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        PlayPill(
          key: const ValueKey('year.playlist.create'),
          label: 'Criar playlist',
          icon: Icons.playlist_add,
          onPressed: busy || chosen.isEmpty || name.text.trim().isEmpty
              ? null
              : create,
        ),
      ],
    );
  }
}
