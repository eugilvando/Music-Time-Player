import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as image;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../domain/track.dart';
import '../library/year_review.dart';
import 'cover_scope.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'playlist_cover_art.dart' show coverTones;
import 'playlist_cover_dialog.dart' show coverColorName;
import 'vivid.dart';
import 'vivid_dialog.dart';
import 'vivid_rows.dart';
import 'year_ring.dart';

/// A year or a month in one picture, drawn at the size it is saved with.
class YearPoster extends StatelessWidget {
  const YearPoster({
    super.key,
    required this.review,
    required this.byId,
    required this.face,
    required this.tone,
    this.tall = true,
    this.hours = true,
    this.artist = true,
    this.songs = true,
  });
  final HeardPeriod review;
  final Map<String, Track> byId;
  final Track? face;
  final Tone tone;
  final bool tall, hours, artist, songs;

  Size get size => Size(1080, tall ? 1920 : 1080);

  @override
  Widget build(BuildContext context) => MediaQuery(
    // The size of the letters of the system is not for a picture.
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
    child: DefaultTextStyle(
      style: TextStyle(
        fontFamily: MtDesign.bodyFont,
        color: tone.ink,
        height: 1.2,
      ),
      child: SizedBox.fromSize(
        size: size,
        child: ColoredBox(
          color: tone.paper,
          child: ClipRect(
            child: Stack(children: tall ? _tall(context) : _square(context)),
          ),
        ),
      ),
    ),
  );

  Widget _title(BuildContext context, double size) => Text(
    switch (review.month) {
      null => uiFormat(context, 'Meu ano\nem música', 'My year\nin music'),
      final month => uiFormat(
        context,
        'Meu ${monthName(context, month)}\nem música',
        'My ${monthName(context, month)}\nin music',
      ),
    },
    style: displayStyle(size, color: tone.ink),
  );

  Widget _brand(double side) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SvgPicture.asset(
        'assets/branding/icon.svg',
        width: side,
        height: side,
        excludeFromSemantics: true,
      ),
      SizedBox(width: side * .32),
      Text(
        'Music Time',
        style: TextStyle(
          fontFamily: MtDesign.brandFont,
          fontWeight: FontWeight.w800,
          fontSize: side * .73,
          letterSpacing: -side * .03,
          color: tone.ink,
        ),
      ),
    ],
  );

  Widget _hours(BuildContext context, double size) =>
      BigNumber(heardTime(context, review.listened), size, tone.ink);

  Widget _plays(BuildContext context, double size) => Text(
    heardSongs(context, review.plays),
    maxLines: 1,
    style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
  );

  Widget _artist(BuildContext context, double size, CrossAxisAlignment side) =>
      Column(
        crossAxisAlignment: side,
        children: [
          Text(
            review.month == null
                ? uiFormat(context, 'Artista do ano', 'Artist of the year')
                : uiFormat(context, 'Artista do mês', 'Artist of the month'),
            style: TextStyle(fontSize: size * .45),
          ),
          SizedBox(height: size * .16),
          FittedTitle(
            review.artists.first.title,
            maxLines: 2,
            minSize: size * .5,
            textAlign: side == CrossAxisAlignment.end
                ? TextAlign.right
                : TextAlign.left,
            style: displayStyle(size, color: tone.ink),
          ),
        ],
      );

  List<Widget> _tall(BuildContext context) {
    final low = hours || artist;
    // What is left out gives its room to the ring.
    final ring = (hours && songs ? 760.0 : 800.0) +
        (low ? 0 : 60) +
        (songs ? 0 : 60);
    final top = songs ? 300.0 : (low ? 380.0 : 470.0);
    return [
      Positioned(left: 72, top: 84, child: _title(context, 82)),
      Positioned(
        right: 72,
        top: 166,
        child: Text('${review.year}', style: displayStyle(82, color: tone.ink)),
      ),
      Positioned(
        left: (1080 - ring) / 2,
        top: top,
        child: YearRing.of(
          review,
          size: ring,
          tone: tone,
          face: face,
        ),
      ),
      if (hours) ...[
        Positioned(
          left: 68,
          top: songs ? 1092 : 1330,
          width: artist ? 500 : 936,
          child: _hours(context, 164),
        ),
        Positioned(
          left: 72,
          top: songs ? 1264 : 1502,
          child: _plays(context, 32),
        ),
      ],
      if (artist && review.artists.isNotEmpty)
        Positioned(
          left: hours ? 590 : 72,
          right: 72,
          top: songs ? 1124 : 1362,
          child: _artist(
            context,
            60,
            hours ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          ),
        ),
      if (songs)
        for (final (i, row) in review.tracks.take(5).indexed)
          Positioned(
            left: 72,
            right: 72,
            top: (low ? 1346.0 : 1240.0) + i * (low ? 92 : 108),
            height: 92,
            child: Row(
              children: [
                SizedBox(
                  width: 70,
                  child: Text(
                    '${i + 1}',
                    style: displayStyle(50, color: tone.ink),
                  ),
                ),
                ToneCover(byId[row.id], 74, radius: 18),
                const SizedBox(width: 26),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        row.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 25),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      Positioned(left: 72, bottom: 40, child: _brand(44)),
    ];
  }

  List<Widget> _square(BuildContext context) => [
    Positioned(
      right: -64,
      top: 196,
      child: YearRing.of(
        review,
        size: 640,
        tone: tone,
        face: face,
      ),
    ),
    Positioned(left: 64, top: 64, child: _title(context, 70)),
    Positioned(
      right: 64,
      top: 64,
      child: Text('${review.year}', style: displayStyle(70, color: tone.ink)),
    ),
    if (hours) ...[
      Positioned(left: 60, top: 240, width: 430, child: _hours(context, 150)),
      Positioned(left: 64, top: 400, child: _plays(context, 29)),
    ],
    if (artist && review.artists.isNotEmpty)
      Positioned(
        left: 64,
        top: hours ? 472 : 290,
        width: 420,
        child: _artist(context, 50, CrossAxisAlignment.start),
      ),
    if (songs)
      for (final (i, row) in review.tracks.take(5).indexed)
        Positioned(
          left: 64,
          top: 656.0 + i * 70,
          width: i < 3 ? 500 : 620,
          height: 70,
          child: Row(
            children: [
              SizedBox(
                width: 48,
                child: Text(
                  '${i + 1}',
                  style: displayStyle(34, color: tone.ink),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: row.title,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(
                        text: '   ${row.artist}',
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
    Positioned(right: 64, bottom: 54, child: _brand(38)),
  ];
}

/// The PNG of what is under [key], at the size it was laid out with.
Future<Uint8List> pictureOf(GlobalKey key) async {
  final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final picture = await box.toImage();
  try {
    final bytes = await picture.toByteData(format: image.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    picture.dispose();
  }
}

/// "4.140 min"
String heardTime(BuildContext context, Duration time) =>
    minutesOf(context, time);

/// "1.088 faixas ouvidas"
String heardSongs(BuildContext context, int plays) => uiFormat(
  context,
  '${thousands(context, plays)} ${plays == 1 ? 'faixa ouvida' : 'faixas ouvidas'}',
  '${thousands(context, plays)} ${plays == 1 ? 'song played' : 'songs played'}',
);

/// The songs of a period that are in the library, the most heard first.
List<Track> songsOfPeriod(HeardPeriod period, List<Track> library) {
  final order = <String, int>{
    for (final (i, row) in period.tracks.indexed)
      if (row.id.isNotEmpty) row.id: i,
  };
  return [
    for (final track in library)
      if (order.containsKey(track.id)) track,
  ]..sort((a, b) => order[a.id]!.compareTo(order[b.id]!));
}

/// The song whose cover stands for a period: of the album heard the most.
Track? faceOfPeriod(HeardPeriod period, List<Track> library) {
  final wanted = [
    for (final row in [...period.albums.take(1), ...period.tracks.take(3)])
      if (row.id.isNotEmpty) row.id,
  ];
  Track? found;
  var place = wanted.length;
  for (final track in library) {
    final at = wanted.indexOf(track.id);
    if (at >= 0 && at < place) (found, place) = (track, at);
    if (place == 0) break;
  }
  return found;
}

/// Opens the picture of a period, and tells when it was saved.
Future<void> savePeriodImage(
  BuildContext context,
  HeardPeriod period,
  List<Track> library, {
  Tone? tone,
}) async {
  final scope = context.getInheritedWidgetOfExactType<CatalogCoverScope>();
  final messenger = ScaffoldMessenger.maybeOf(context);
  final done = uiFormat(context, 'Imagem salva', 'Image saved');
  final shown = {
    for (final row in period.tracks.take(5))
      if (row.id.isNotEmpty) row.id,
  };
  final dialog = YearImageDialog(
    review: period,
    byId: {
      for (final track in library)
        if (shown.contains(track.id)) track.id: track,
    },
    face: faceOfPeriod(period, library),
    tone: tone,
  );
  final saved = await showDialog<bool>(
    context: context,
    // The covers also inside the dialog, which opens over the page.
    builder: (_) => scope == null
        ? dialog
        : CatalogCoverScope(
            cache: scope.cache,
            revision: scope.revision,
            child: dialog,
          ),
  );
  if (saved == true) messenger?.showSnackBar(Notice(content: Text(done)));
}

/// The dark button of a card, whatever the theme.
class InkPill extends StatelessWidget {
  const InkPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.play_arrow,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: mtInk,
      foregroundColor: mtPaper,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      shape: const StadiumBorder(),
    ),
    onPressed: onPressed,
    icon: icon == null ? null : MtIcon(icon!, size: 18, color: mtPaper),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Opens the picture of a card.
class ImageDot extends StatelessWidget {
  const ImageDot({
    super.key,
    required this.ink,
    required this.onPressed,
    this.size = 44,
  });
  final Color ink;
  final double size;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: uiFormat(context, 'Salvar imagem', 'Save image'),
    style: IconButton.styleFrom(
      foregroundColor: ink,
      side: BorderSide(color: ink, width: 2),
      minimumSize: Size.square(size),
    ),
    onPressed: onPressed,
    icon: MtIcon(Icons.image_outlined, size: size * .45, color: ink),
  );
}

/// Chooses how the picture of a year or of a month looks and saves it. True when saved.
class YearImageDialog extends StatefulWidget {
  const YearImageDialog({
    super.key,
    required this.review,
    required this.byId,
    required this.face,
    this.tone,
  });

  /// The color it opens with, when it is one of the colors.
  final Tone? tone;
  final HeardPeriod review;
  final Map<String, Track> byId;
  final Track? face;
  @override
  State<YearImageDialog> createState() => _YearImageDialogState();
}

class _YearImageDialogState extends State<YearImageDialog> {
  final poster = GlobalKey();
  bool tall = true, hours = true, artist = true, songs = true;
  bool saving = false, failed = false;
  int? picked;

  static const ink = Tone(mtInk, mtPaper, Color(0xff2b2820));

  Future<void> save() async {
    setState(() {
      saving = true;
      failed = false;
    });
    final name = switch (widget.review.month) {
      null => uiFormat(context, 'Meu ano em música', 'My year in music'),
      final month => uiFormat(
        context,
        'Meu ${monthName(context, month)} em música',
        'My ${monthName(context, month)} in music',
      ),
    };
    try {
      final location = await getSaveLocation(
        suggestedName: '$name ${widget.review.year}.png',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PNG', extensions: ['png']),
        ],
      );
      if (location != null) {
        final bytes = await pictureOf(poster);
        await XFile.fromData(
          bytes,
          mimeType: 'image/png',
        ).saveTo(location.path);
        if (mounted) Navigator.pop(context, true);
        return;
      }
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => saving = false);
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );

  Widget shown(String key, String text, bool value, ValueChanged<bool> set) =>
      SwitchListTile(
        key: ValueKey('year.image.$key'),
        contentPadding: EdgeInsets.zero,
        title: Text(
          text,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
        value: value,
        onChanged: (next) => setState(() => set(next)),
      );

  @override
  Widget build(BuildContext context) {
    String t(String pt, String en) => uiFormat(context, pt, en);
    final screen = MediaQuery.sizeOf(context);
    final colors = Theme.of(context).colorScheme;
    final tones = [
      (accentTone(context), t('Destaque', 'Accent')),
      for (final i in const [0, 2, 3])
        (coverTones[i], coverColorName(context, i)),
      (ink, coverColorName(context, 7)),
      for (var i = 8; i < coverTones.length; i++)
        (coverTones[i], coverColorName(context, i)),
    ];
    final color =
        picked ??
        math.max(
          0,
          tones.indexWhere(
            (tone) => tone.$1.paper == widget.tone?.fixed.paper,
          ),
        );
    final month = widget.review.month;
    final wide = screen.width >= 860;
    final high = wide
        ? math.max(220.0, math.min(576.0, screen.height - 300))
        : math.max(180.0, math.min(360.0, screen.height * .4));
    final preview = SizedBox(
      width: tall ? high * 9 / 16 : math.min(high, 340),
      height: tall ? high : math.min(high, 340),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: FittedBox(
          child: RepaintBoundary(
            key: poster,
            child: YearPoster(
              review: widget.review,
              byId: widget.byId,
              face: widget.face,
              tone: tones[color].$1,
              tall: tall,
              hours: hours,
              artist: artist,
              songs: songs,
            ),
          ),
        ),
      ),
    );
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        heading(t('Formato', 'Format')),
        MtSegments<bool>(
          keyPrefix: 'year.image.tall',
          value: tall,
          items: {true: 'Vertical', false: t('Quadrada', 'Square')},
          onChanged: (value) => setState(() => tall = value),
        ),
        const SizedBox(height: 26),
        heading(t('Cor', 'Color')),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, (tone, name)) in tones.indexed)
              Semantics(
                selected: i == color,
                button: true,
                label: name,
                child: Tooltip(
                  message: name,
                  child: InkWell(
                    key: ValueKey('year.image.color.$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => picked = i),
                    child: Container(
                      width: 48,
                      height: 48,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: i == color
                              ? colors.onSurface
                              : Colors.transparent,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone.paper,
                          border: Border.all(color: colors.outlineVariant),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        shown(
          'hours',
          t('Minutos e faixas', 'Minutes and songs'),
          hours,
          (value) => hours = value,
        ),
        const Divider(height: 1),
        shown(
          'artist',
          month == null
              ? t('Artista do ano', 'Artist of the year')
              : t('Artista do mês', 'Artist of the month'),
          artist,
          (value) => artist = value,
        ),
        const Divider(height: 1),
        shown(
          'songs',
          month == null
              ? t('Músicas do ano', 'Songs of the year')
              : t('Músicas do mês', 'Songs of the month'),
          songs,
          (value) => songs = value,
        ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              t(
                'Não foi possível salvar a imagem.',
                'Could not save the image.',
              ),
              style: TextStyle(color: colors.error),
            ),
          ),
      ],
    );
    return MtDialog(
      tone: tealTone,
      title: Text(t('Salvar imagem', 'Save image')),
      detail: Text(
        month == null
            ? '${widget.review.year}'
            : MaterialLocalizations.of(context).formatMonthYear(
                DateTime(widget.review.year, month),
              ),
      ),
      content: SizedBox(
        width: 780,
        child: SingleChildScrollView(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 340,
                      height: high,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: preview,
                      ),
                    ),
                    const SizedBox(width: 44),
                    Expanded(child: options),
                  ],
                )
              : Column(
                  children: [preview, const SizedBox(height: 24), options],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const UiText('Cancelar'),
        ),
        PlayPill(
          key: const ValueKey('year.image.save'),
          label: t('Salvar PNG', 'Save PNG'),
          icon: Icons.download,
          onPressed: saving ? null : save,
        ),
      ],
    );
  }
}
