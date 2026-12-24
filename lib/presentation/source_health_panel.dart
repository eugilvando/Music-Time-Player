import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/track.dart';
import '../offline/download_manager.dart';
import '../settings/app_settings.dart';
import '../sources/provider_connections.dart';
import '../sources/source_health.dart';
import 'design_icon.dart';
import 'ui_language.dart';

/// Which sources of the network answer, what waits for them and what the app
/// does about it.
class SourceHealthPanel extends StatefulWidget {
  const SourceHealthPanel({
    super.key,
    required this.health,
    required this.providers,
    required this.downloads,
    required this.settings,
    this.onOpenDownloads,
  });
  final SourceHealth health;
  final ProviderConnections providers;
  final DownloadManager downloads;
  final AppSettings settings;
  final VoidCallback? onOpenDownloads;
  @override
  State<SourceHealthPanel> createState() => _SourceHealthPanelState();
}

class _SourceHealthPanelState extends State<SourceHealthPanel> {
  List<String> sources = const [];
  Map<String, int> waiting = const {};

  /// The time to the next check goes by.
  Timer? clock;

  @override
  void initState() {
    super.initState();
    widget.health.addListener(refresh);
    widget.downloads.addListener(later);
    clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && widget.health.outages.isNotEmpty) setState(() {});
    });
    unawaited(refresh());
  }

  @override
  void dispose() {
    clock?.cancel();
    widget.health.removeListener(refresh);
    delay?.cancel();
    widget.downloads.removeListener(later);
    super.dispose();
  }

  /// Downloads tell their progress twice a second: it is not worth counting
  /// everything that waits each time.
  Timer? delay;
  void later() {
    if (widget.health.outages.isEmpty && waiting.isEmpty) return;
    delay ??= Timer(const Duration(seconds: 2), () {
      delay = null;
      if (mounted) unawaited(refresh());
    });
  }

  int _ticket = 0;
  Future<void> refresh() async {
    final ticket = ++_ticket;
    final folders = await widget.downloads.store.localSources();
    final next = widget.providers.networkSources([
      for (final row in folders) row['id'] as String,
    ]);
    final held = widget.health.outages.isEmpty
        ? const <String, int>{}
        : await widget.downloads.waiting();
    if (!mounted || ticket != _ticket) return;
    setState(() {
      sources = next;
      waiting = held;
    });
  }

  String until(DateTime? next) {
    if (next == null) return '';
    final left = next.difference(DateTime.now());
    final minutes = (left.inSeconds / 60).ceil();
    return minutes <= 1
        ? uiFormat(
            context,
            'Próxima verificação em menos de 1 min.',
            'Next check in less than 1 min.',
          )
        : uiFormat(
            context,
            'Próxima verificação em $minutes min.',
            'Next check in $minutes min.',
          );
  }

  Widget row(String key) {
    final colors = Theme.of(context).colorScheme;
    final (name, kind) = widget.providers.sourceName(key);
    final outage = widget.health.outage(key);
    final since = outage == null
        ? null
        : TimeOfDay.fromDateTime(outage.since).format(context);
    final soft = TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant);
    return Padding(
      key: ValueKey('health.$key'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 10,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '● ',
                      style: TextStyle(
                        color: outage == null
                            ? const Color(0xff6fae3c)
                            : colors.primary,
                      ),
                    ),
                    TextSpan(
                      text: ui(
                        context,
                        outage == null ? 'Disponível' : 'Fora do ar',
                      ),
                      style: TextStyle(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: outage == null
                          ? ' · $kind'
                          : ' · ${uiFormat(context, 'desde $since', 'since $since')}. '
                                '${outage.checking ? ui(context, 'Verificando…') : until(outage.next)}',
                    ),
                  ],
                ),
                style: soft,
              ),
            ],
          ),
          if (outage != null)
            OutlinedButton(
              key: ValueKey('health.check.$key'),
              onPressed: outage.checking
                  ? null
                  : () => unawaited(widget.health.check(key)),
              child: const UiText('Verificar agora'),
            ),
        ],
      ),
    );
  }

  Widget choice(String key, String title, [String? detail]) => SwitchListTile(
    key: ValueKey('settings.$key'),
    contentPadding: const EdgeInsets.symmetric(vertical: 4),
    title: UiText(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    subtitle: detail == null ? null : UiText(detail),
    value: widget.settings.visualBool(key),
    onChanged: (value) => widget.settings.updateVisual(key, value),
  );

  @override
  Widget build(BuildContext context) {
    final held = waiting.values.fold(0, (sum, count) => sum + count);
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final key in sources) ...[
            row(key),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
          ],
          choice(
            'offline_auto',
            'Modo offline automático',
            'Liga sem conexão e desliga quando ela volta.',
          ),
          choice(
            'source_notices',
            'Avisar quando uma fonte sair do ar ou voltar',
          ),
          if (held > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 20,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const UiText(
                        'Downloads em espera',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          for (final MapEntry(:key, value: count)
                              in waiting.entries)
                            '${uiCount(context, count, 'música', 'músicas')} · ${widget.providers.sourceName(key).$1}',
                        ].join('\n'),
                        key: const ValueKey('health.waiting'),
                      ),
                    ],
                  ),
                  if (widget.onOpenDownloads != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenDownloads,
                      icon: const MtIcon(Icons.download, size: 18),
                      label: const UiText('Ver downloads'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// How many of [tracks] cannot play while the source named [key] is down.
int missingWithout(String key, Iterable<Track> tracks, Set<String> copies) =>
    tracks
        .where((t) => sourceKeyOf(t) == key && !copies.contains(t.id))
        .length;
