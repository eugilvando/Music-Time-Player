import 'package:flutter/material.dart';

import '../domain/track.dart';
import 'design_icon.dart';
import 'dialog_fields.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';

/// Everything the app knows of a song and what can be done with it.
class TrackDetails extends StatelessWidget {
  const TrackDetails({
    super.key,
    required this.track,
    required this.plays,
    required this.lastPlayed,
    required this.offline,
    required this.onPlay,
    required this.onNext,
    required this.onQueue,
    required this.onOffline,
    required this.onEdit,
  });
  final Track track;
  final int plays;
  final DateTime? lastPlayed;

  /// It plays without internet.
  final bool offline;
  final VoidCallback onPlay, onNext, onQueue, onOffline, onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dates = MaterialLocalizations.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 640;
    String day(DateTime? at) =>
        at == null ? '' : dates.formatShortDate(at.toLocal());
    final duration = clock(track.duration);
    final format = track.format.isEmpty
        ? ''
        : track.format.replaceAll('.', '').toUpperCase();
    final facts = [
      ('Última vez', plays == 0 ? ui(context, 'Nunca tocou') : day(lastPlayed)),
      ('Adicionada', day(track.addedAt)),
      ('Gêneros', track.genreNames.join('; ')),
      (
        'Faixa e disco',
        [
          if (track.trackNumber != null) '${track.trackNumber}',
          if (track.discNumber != null)
            '${ui(context, 'Disco').toLowerCase()} ${track.discNumber}',
        ].join(', '),
      ),
      (
        'Fonte',
        track.localPath == null
            ? track.provider
            : ui(context, 'Arquivo local'),
      ),
      (
        'Sem internet',
        ui(context, offline ? 'Toca neste computador' : 'Precisa de conexão'),
      ),
    ].where((fact) => fact.$2.isNotEmpty).toList();
    Widget fact((String, String) fact) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          UiText(
            fact.$1,
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
          SelectableText(
            fact.$2,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    final tiles = Column(
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: FactTile(
                thousands(context, plays),
                ui(context, plays == 1 ? 'reprodução' : 'reproduções'),
                coralTone,
              ),
            ),
            if (duration.isNotEmpty)
              Expanded(
                child: FactTile(
                  duration,
                  uiFormat(context, 'duração', 'length'),
                  amberTone,
                ),
              ),
          ],
        ),
        if (format.isNotEmpty)
          SizedBox(
            width: double.infinity,
            child: FactTile(
              format,
              uiFormat(context, 'formato do arquivo', 'file format'),
              tealTone,
            ),
          ),
      ],
    );
    void leave(VoidCallback after) {
      Navigator.pop(context);
      after();
    }

    return MtDialog(
      tone: violetTone,
      title: Text(track.title, maxLines: 3, overflow: TextOverflow.ellipsis),
      detail: Text(
        [
          track.mainArtist,
          if (guestLine(context, track) case final guests
              when guests.isNotEmpty)
            guests,
          if (track.album.isNotEmpty) track.album,
          if (track.year != null) '${track.year}',
        ].join(' · '),
      ),
      content: SizedBox(
        width: 580,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 22,
                  children: [
                    dialogCover(track, 178),
                    Expanded(child: tiles),
                  ],
                )
              else ...[
                Center(child: dialogCover(track, 150)),
                const SizedBox(height: 18),
                tiles,
              ],
              const SizedBox(height: 20),
              for (var i = 0; i < facts.length; i += wide ? 2 : 1)
                wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 28,
                        children: [
                          Expanded(child: fact(facts[i])),
                          Expanded(
                            child: i + 1 < facts.length
                                ? fact(facts[i + 1])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      )
                    : fact(facts[i]),
              if (track.sourceFilePath.isNotEmpty)
                fact(('Arquivo', track.sourceFilePath)),
            ],
          ),
        ),
      ),
      actions: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (final (icon, tip, act) in [
              (Icons.chevron_right, 'Tocar a seguir', onNext),
              (Icons.queue_music, 'Adicionar à fila', onQueue),
              if (!offline)
                (Icons.download, 'Disponibilizar offline', onOffline),
            ])
              IconButton.outlined(
                tooltip: ui(context, tip),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(44),
                  side: BorderSide(
                    color: colors.onSurface.withValues(alpha: .22),
                  ),
                ),
                onPressed: () => leave(act),
                icon: MtIcon(icon, size: 20),
              ),
          ],
        ),
        TextButton(
          onPressed: () => leave(onEdit),
          child: const UiText('Editar informações'),
        ),
        FilledButton.icon(
          onPressed: () => leave(onPlay),
          icon: MtIcon(Icons.play_arrow, size: 18, color: colors.surface),
          label: const UiText('Tocar'),
        ),
      ],
    );
  }
}
