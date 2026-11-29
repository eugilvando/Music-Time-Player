import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../application/player_controller.dart';
import '../../platform/output_equalizer.dart';
import '../../settings/equalizer_presets.dart';
import '../../sources/provider_connections.dart';
import '../design_icon.dart';
import '../settings_dialog.dart' show SettingsCategory;
import '../ui_language.dart';
import 'mobile_host.dart';
import 'mobile_style.dart';

class MobileSettingsMenu extends StatelessWidget {
  const MobileSettingsMenu({
    super.key,
    required this.openCategory,
    required this.openOffline,
    required this.openEqualizer,
  });
  final ValueChanged<SettingsCategory> openCategory;
  final VoidCallback openOffline, openEqualizer;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String, VoidCallback)>[
      (
        'Fontes de música',
        'OneDrive, aparelho e servidores',
        () => openCategory(SettingsCategory.onedrive),
      ),
      ('Offline e downloads', 'Modo offline, cache e espaço', openOffline),
      ('Equalizador', '5 bandas e presets', openEqualizer),
      (
        'Reprodução e áudio',
        'Transições e Play contínuo',
        () => openCategory(SettingsCategory.playback),
      ),
      (
        'Geral e aparência',
        'Tema, destaque, ícones e idioma',
        () => openCategory(SettingsCategory.general),
      ),
      (
        'Interface e player',
        'Início, letras e informações',
        () => openCategory(SettingsCategory.customization),
      ),
      (
        'Biblioteca e metadados',
        'Organização do catálogo',
        () => openCategory(SettingsCategory.library),
      ),
      (
        'Integrações',
        'Last.fm e ListenBrainz',
        () => openCategory(SettingsCategory.lastfm),
      ),
      (
        'Backup e restauração',
        'Arquivo .mtbackup',
        () => openCategory(SettingsCategory.data),
      ),
      (
        'Sobre',
        'Versão e licenças',
        () => openCategory(SettingsCategory.about),
      ),
    ];
    return ListView.separated(
      key: const PageStorageKey('mobile.settings'),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 20),
      itemBuilder: (context, i) => ListTile(
        key: ValueKey('mobile.settings.$i'),
        minTileHeight: 68,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        title: UiText(
          rows[i].$1,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: UiText(rows[i].$2, style: mobileMuted(context)),
        trailing: const MtIcon(Icons.chevron_right),
        onTap: rows[i].$3,
      ),
    );
  }
}

class MobileOffline extends StatefulWidget {
  const MobileOffline({
    super.key,
    required this.host,
    required this.openCategory,
  });
  final MobileHost host;
  final ValueChanged<SettingsCategory> openCategory;
  @override
  State<MobileOffline> createState() => _MobileOfflineState();
}

class _MobileOfflineState extends State<MobileOffline> {
  List<Map<String, Object?>> tasks = [];
  Map<String, int> use = {};
  Timer? delay;
  bool failed = false;
  MobileHost get host => widget.host;

  @override
  void initState() {
    super.initState();
    host.downloads.addListener(schedule);
    unawaited(load());
  }

  void schedule() {
    if (delay?.isActive ?? false) return;
    delay = Timer(const Duration(seconds: 1), () => unawaited(load()));
  }

  Future<void> load() async {
    try {
      final rows = await host.store.downloadTasks(includeCovers: false);
      final values = await host.storageUse();
      if (!mounted) return;
      setState(() {
        tasks = rows.where((r) => r['status'] != 'complete').toList();
        use = values;
        failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    delay?.cancel();
    host.downloads.removeListener(schedule);
    super.dispose();
  }

  String size(BuildContext context, int bytes) {
    final value = (bytes / 1e9).toStringAsFixed(1);
    return uiFormat(context, '${value.replaceAll('.', ',')} GB', '$value GB');
  }

  @override
  Widget build(BuildContext context) {
    final settings = host.settings;
    final scheme = Theme.of(context).colorScheme;
    final permanent = use['permanent'] ?? 0;
    final cache = use['cache'] ?? 0;
    final limit = (settings.visualNumber('cache_gb', 10) * 1e9).round();
    final total = permanent + limit;
    Widget toggle(String label, String help, String key, bool fallback) =>
        MobileSwitch(
          label: label,
          help: help,
          value: settings.visualBool(key, fallback: fallback),
          onChanged: (value) =>
              unawaited(settings.updateVisual(key, value)),
        );
    return ListView(
      key: const ValueKey('mobile.offline'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const UiText(
                'Armazenamento do app',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 8,
                  child: ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Row(
                      children: [
                        for (final (bytes, color) in [
                          (permanent, scheme.primary),
                          (cache, const Color(0xff8ab4f8)),
                          (
                            (total - permanent - cache).clamp(0, total),
                            Colors.transparent,
                          ),
                        ])
                          if (total > 0 && bytes * 1000 ~/ total > 0)
                            Expanded(
                              flex: bytes * 1000 ~/ total,
                              child: ColoredBox(
                                color: color,
                                child: const SizedBox.expand(),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                uiFormat(
                  context,
                  'Permanentes ${size(context, permanent)} · Cache ${size(context, cache)} · Limite do cache ${size(context, limit)}',
                  'Permanent ${size(context, permanent)} · Cache ${size(context, cache)} · Cache limit ${size(context, limit)}',
                ),
                style: mobileMuted(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        toggle(
          'Modo offline',
          'Mostra e toca só o que está no aparelho.',
          'offline_only',
          false,
        ),
        toggle(
          'Cache automático',
          'Pré-carrega as próximas faixas.',
          'cache_enabled',
          true,
        ),
        const SizedBox(height: 12),
        const MobileHeading('Em andamento'),
        const SizedBox(height: 8),
        if (failed)
          const UiText('Não foi possível consultar os downloads.')
        else if (tasks.isEmpty)
          UiText('Nenhum download em andamento.', style: mobileMuted(context)),
        for (final row in tasks.take(30)) download(context, row),
        const SizedBox(height: 16),
        MobileButton(
          label: 'Gerenciar downloads',
          onPressed: () => widget.openCategory(SettingsCategory.downloads),
        ),
        const SizedBox(height: 8),
        MobileButton(
          label: 'Cache e offline',
          onPressed: () => widget.openCategory(SettingsCategory.cache),
        ),
      ],
    );
  }

  Widget download(BuildContext context, Map<String, Object?> row) {
    final id = row['id'] as String;
    final received = row['received'] as int? ?? 0;
    final total = row['total'] as int? ?? 0;
    final stopped = {'paused', 'failed', 'error'}.contains(row['status']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  row['title'] as String? ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: total > 0
                      ? (received / total).clamp(0.0, 1.0).toDouble()
                      : 0,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          MobileButton(
            label: stopped ? 'Retomar' : 'Pausar',
            onPressed: () async {
              if (stopped) {
                unawaited(host.downloads.retry(id));
              } else {
                await host.downloads.pause(id);
              }
              schedule();
            },
          ),
        ],
      ),
    );
  }
}

class MobileEqualizer extends StatefulWidget {
  const MobileEqualizer({
    super.key,
    required this.host,
    required this.openCategory,
  });
  final MobileHost host;
  final ValueChanged<SettingsCategory> openCategory;
  @override
  State<MobileEqualizer> createState() => _MobileEqualizerState();
}

const _presets = [
  ('Plano', 'builtin:Neutro'),
  ('Graves', 'builtin:Reforço de graves'),
  ('Vocal', 'builtin:Voz'),
  ('Agudos', 'builtin:Reforço de agudos'),
];

const _bands = ['60', '230', '910', '3,6k', '14k'];

class _MobileEqualizerState extends State<MobileEqualizer> {
  bool busy = false;
  bool failed = false;
  List<double>? dragging;
  MobileHost get host => widget.host;

  List<double> get gains {
    final settings = host.settings;
    final id = settings.visualChoice('eq_preset', 'manual');
    final preset = id.startsWith('builtin:')
        ? equalizerPresets[id.substring(8)]
        : id.startsWith('custom:')
        ? decodeEqualizerPresets(
            settings.visualChoice('eq_presets', '{}'),
          )[id.substring(7)]
        : null;
    return preset ??
        [
          for (final f in PlayerController.equalizerFrequencies)
            settings.visualNumber('eq_$f', 0),
        ];
  }

  /// Applies before saving, so a failure leaves the settings untouched.
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await action();
      await host.rememberEqualizer();
    } catch (_) {
      failed = true;
    }
    if (mounted) {
      setState(() {
        busy = false;
        dragging = null;
      });
    }
  }

  Future<void> saveGains(List<double> values) async {
    for (var i = 0; i < values.length; i++) {
      await host.settings.updateVisual(
        'eq_${PlayerController.equalizerFrequencies[i]}',
        values[i],
      );
    }
  }

  Future<void> choose(String id) => run(() async {
    final values = equalizerPresets[id.substring(8)]!;
    await applyConfiguredEqualizer(
      host.player,
      host.settings,
      preset: id,
      enabled: true,
    );
    await saveGains(values);
    await host.settings.updateVisual('eq_preset', id);
    await host.settings.updateVisual('eq_enabled', true);
  });

  Future<void> manual(List<double> values) => run(() async {
    await host.player.setEqualizer(true, values);
    await saveGains(values);
    await host.settings.updateVisual('eq_preset', 'manual');
    await host.settings.updateVisual('eq_enabled', true);
  });

  Future<void> enable(bool value) => run(() async {
    await applyConfiguredEqualizer(host.player, host.settings, enabled: value);
    await host.settings.updateVisual('eq_enabled', value);
  });

  @override
  Widget build(BuildContext context) {
    final settings = host.settings;
    final scheme = Theme.of(context).colorScheme;
    final selected = settings.visualChoice('eq_preset', 'manual');
    final values = dragging ?? gains;
    return ListView(
      key: const ValueKey('mobile.equalizer'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        MobileSwitch(
          label: 'Equalizador ativado',
          value: settings.visualBool('eq_enabled', fallback: false),
          onChanged: busy ? null : (value) => unawaited(enable(value)),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, id) in _presets)
              ChoiceChip(
                label: UiText(label),
                selected: selected == id,
                onSelected: busy ? null : (_) => unawaited(choose(id)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              for (var i = 0; i < _bands.length; i++)
                Expanded(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${values[i].round() > 0 ? '+' : ''}${values[i].round()} dB',
                          maxLines: 1,
                          style: mobileMuted(context),
                        ),
                      ),
                      SizedBox(
                        height: 220,
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Slider(
                            key: ValueKey('mobile.equalizer.$i'),
                            value: values[i].clamp(-12.0, 12.0).toDouble(),
                            min: -12,
                            max: 12,
                            divisions: 24,
                            semanticFormatterCallback: (v) =>
                                '${_bands[i]} Hz: ${v.round()} dB',
                            onChanged: busy
                                ? null
                                : (v) => setState(
                                    () =>
                                        dragging = List.of(dragging ?? gains)
                                          ..[i] = v,
                                  ),
                            onChangeEnd: (v) => unawaited(
                              manual(List.of(dragging ?? gains)..[i] = v),
                            ),
                          ),
                        ),
                      ),
                      Text(_bands[i], style: mobileMuted(context)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (failed) ...[
          const SizedBox(height: 12),
          UiText(
            'O motor não conseguiu aplicar o equalizador.',
            style: TextStyle(color: scheme.error),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xff2a2414),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xff8c732f)),
          ),
          child: const UiText(
            'Perfis AutoEQ com filtros de graves ou agudos (shelf) ainda não funcionam no Android. As 5 bandas funcionam normalmente.',
            style: TextStyle(fontSize: 13, color: Color(0xfff2e6c4)),
          ),
        ),
        const SizedBox(height: 16),
        MobileButton(
          label: 'Presets e opções avançadas',
          onPressed: () => widget.openCategory(SettingsCategory.playback),
        ),
      ],
    );
  }
}

/// Shown while Microsoft waits for the code typed in the browser.
class MobileCode extends StatefulWidget {
  const MobileCode({super.key, required this.connection});
  final ProviderConnections connection;
  @override
  State<MobileCode> createState() => _MobileCodeState();
}

class _MobileCodeState extends State<MobileCode> {
  bool copied = false;
  bool failed = false;

  @override
  Widget build(BuildContext context) {
    final connection = widget.connection;
    final code = connection.pendingMicrosoftCode;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      key: const ValueKey('mobile.code'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: connection.cancelMicrosoftLogin,
            icon: const MtIcon(Icons.chevron_left),
            label: const UiText('Voltar'),
          ),
        ),
        const SizedBox(height: 12),
        UiText('Entrar no OneDrive', style: mobileTitle(context, 28)),
        const SizedBox(height: 12),
        UiText(
          'Copie o código, abra a página da Microsoft e cole para autorizar o acesso somente de leitura.',
          style: mobileMuted(context, 14),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SelectableText(
              code?.userCode ?? '',
              style: mobileTitle(context, 34).copyWith(letterSpacing: 6),
            ),
          ),
        ),
        const SizedBox(height: 20),
        MobileButton(
          label: copied
              ? 'Código copiado — abrir navegador'
              : 'Copiar código e abrir navegador',
          filled: true,
          onPressed: code == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: code.userCode));
                  if (mounted) setState(() => copied = true);
                  final opened = await connection.openMicrosoftVerification();
                  if (mounted) setState(() => failed = !opened);
                },
        ),
        const SizedBox(height: 16),
        if (failed)
          Text(
            code?.verificationUri.toString() ?? '',
            textAlign: TextAlign.center,
          ),
        UiText(
          'Aguardando autorização…',
          textAlign: TextAlign.center,
          style: mobileMuted(context),
        ),
      ],
    );
  }
}
