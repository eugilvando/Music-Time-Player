import 'package:flutter/material.dart';

import '../application/scrobblers.dart';
import '../sources/provider_connections.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// The services that keep the history, with how each one is doing.
Future<void> showScrobblers(
  BuildContext context, {
  required ProviderConnections providers,
  required bool offline,
  required VoidCallback onSettings,
}) => showDialog<void>(
  context: context,
  builder: (dialog) => MtDialog(
    title: const UiText('Status dos scrobblers'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: ScrobblerList(providers: providers, offline: offline),
      ),
    ),
    actions: [
      TextButton(
        key: const ValueKey('scrobblers.settings'),
        onPressed: () {
          Navigator.pop(dialog);
          onSettings();
        },
        child: const UiText('Abrir integrações'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(dialog),
        child: const UiText('Fechar'),
      ),
    ],
  ),
);

class ScrobblerList extends StatefulWidget {
  const ScrobblerList({
    super.key,
    required this.providers,
    required this.offline,
  });
  final ProviderConnections providers;
  final bool offline;
  @override
  State<ScrobblerList> createState() => _ScrobblerListState();
}

class _ScrobblerListState extends State<ScrobblerList> {
  List<ScrobblerStatus>? services;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    widget.providers.addListener(read);
    read();
  }

  @override
  void dispose() {
    widget.providers.removeListener(read);
    super.dispose();
  }

  Future<void> read() async {
    try {
      final next = await readScrobblers(widget.providers);
      if (mounted) setState(() => services = next);
    } catch (_) {
      if (mounted) setState(() => services ??= const []);
    }
  }

  Future<void> send() async {
    setState(() => sending = true);
    await Future.wait([
      widget.providers.flushScrobbles(),
      widget.providers.listenBrainz.flush(),
    ]);
    await read();
    if (mounted) setState(() => sending = false);
  }

  String when(DateTime value) {
    final at = value.toLocal(), now = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final time = '${two(at.hour)}:${two(at.minute)}';
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    if (today) return uiFormat(context, 'hoje, $time', 'today, $time');
    return uiFormat(
      context,
      '${two(at.day)}/${two(at.month)}, $time',
      '${two(at.month)}/${two(at.day)}, $time',
    );
  }

  /// What is happening now, in a few words, and whether it needs attention.
  (String, Tone) state(ScrobblerStatus service) {
    if (service.signIn) {
      return (ui(context, 'Precisa reconectar'), roseTone);
    }
    if (widget.offline) return (ui(context, 'Modo offline'), amberTone);
    if (!service.sends && !service.nowPlaying) {
      return (ui(context, 'Envio desligado'), nightTone(context));
    }
    if (!service.sends) {
      return (ui(context, 'Só o que está tocando'), amberTone);
    }
    return (ui(context, 'Enviando'), limeTone);
  }

  Widget card(ScrobblerStatus service) {
    final colors = Theme.of(context).colorScheme;
    final (text, tone) = state(service);
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    return PaperPanel(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
      child: Column(
        key: ValueKey('scrobbler.${service.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service.name,
                      style: displayStyle(22, color: colors.onSurface),
                    ),
                    if (service.user.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(service.user, style: muted),
                      ),
                  ],
                ),
              ),
              TonePill(text, tone),
            ],
          ),
          const SizedBox(height: 14),
          if (service.lastAt case final at?)
            Text(
              '${uiFormat(context, 'Último envio', 'Last sent')} '
              '${when(at)} · ${service.lastTitle}, ${service.lastArtist}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            )
          else
            const UiText(
              'Nada enviado ainda.',
              style: TextStyle(fontSize: 14),
            ),
          if (service.waiting > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                uiFormat(
                  context,
                  service.waiting == 1
                      ? '1 reprodução esperando para ser enviada'
                      : '${service.waiting} reproduções esperando para serem enviadas',
                  service.waiting == 1
                      ? '1 play waiting to be sent'
                      : '${service.waiting} plays waiting to be sent',
                ),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          if (service.refused > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                uiFormat(
                  context,
                  service.refused == 1
                      ? '1 recusada pelo serviço'
                      : '${service.refused} recusadas pelo serviço',
                  '${service.refused} refused by the service',
                ),
                style: muted,
              ),
            ),
          SwitchListTile(
            key: ValueKey('scrobbler.${service.name}.send'),
            contentPadding: EdgeInsets.zero,
            title: const UiText('Enviar reproduções', style: settingLabel),
            value: service.sends,
            onChanged: service.signIn
                ? null
                : (value) => widget.providers.run(
                    () => widget.providers.preferences.setBool(
                      service.sendKey,
                      value,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = this.services;
    if (services == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (services.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: UiText('Nenhum serviço conectado.'),
      );
    }
    final waiting = services.fold(0, (sum, s) => sum + s.waiting);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const SizedBox(height: 2),
        for (final service in services) card(service),
        if (waiting > 0 && !widget.offline)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('scrobblers.send'),
              onPressed: sending ? null : send,
              icon: const MtIcon(Icons.backup_outlined, size: 18),
              label: const UiText('Enviar pendentes'),
            ),
          ),
      ],
    );
  }
}
