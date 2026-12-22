import '../platform/output_equalizer.dart';
import 'playback_transition_settings.dart';

import 'package:file_selector/file_selector.dart';

import '../settings/parametric_eq.dart';
import 'design_icon.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../application/player_controller.dart';
import '../settings/app_settings.dart';
import '../settings/equalizer_presets.dart';

class EqualizerPanel extends StatefulWidget {
  const EqualizerPanel({
    super.key,
    required this.controller,
    required this.settings,
    this.outputs,
  });
  final PlayerController controller;
  final AppSettings settings;
  final OutputEqualizer? outputs;
  @override
  State<EqualizerPanel> createState() => _EqualizerPanelState();
}

class _EqualizerPanelState extends State<EqualizerPanel> {
  bool busy = false;
  String? error;
  List<double> get gains => [
    for (final f in PlayerController.equalizerFrequencies)
      widget.settings.visualNumber('eq_$f', 0),
  ];
  Map<String, ParametricEqProfile> get parametric => decodeParametricProfiles(
    widget.settings.visualChoice('eq_autoeq_profiles', '{}'),
  );
  ParametricEqProfile? get activeProfile =>
      parametricFor(selection, parametric);

  bool get enabled =>
      widget.settings.visualBool('eq_enabled', fallback: false);

  /// Band being dragged and its gain, before it is applied.
  int? dragBand;
  double dragGain = 0;

  /// The gains on screen: the saved ones or the fader being dragged.
  List<double> get shownGains => [
    for (var i = 0; i < gains.length; i++) i == dragBand ? dragGain : gains[i],
  ];
  double? dragPreamp;
  double get preamp =>
      dragPreamp ?? widget.settings.visualNumber('eq_preamp', 0);
  Map<String, List<double>> get custom =>
      decodeEqualizerPresets(widget.settings.visualChoice('eq_presets', '{}'));
  Map<String, List<double>> get presets => {
    for (final entry in equalizerPresets.entries)
      'builtin:${entry.key}': entry.value,
    for (final entry in custom.entries) 'custom:${entry.key}': entry.value,
  };
  String get selection {
    final saved = widget.settings.visualChoice('eq_preset', '');
    if (parametricFor(saved, parametric) != null) return saved;
    final current = gains;
    final matches = presets.entries
        .where(
          (entry) => List.generate(
            5,
            (i) => entry.value[i] == current[i],
          ).every((v) => v),
        )
        .map((e) => e.key)
        .toList();
    final preferred = widget.settings.visualChoice('eq_preset', '');
    if (preferred == 'manual') return 'manual';
    return matches.contains(preferred)
        ? preferred
        : matches.firstOrNull ?? 'manual';
  }

  Future<void> persist(String key, Object value) async {
    await widget.settings.updateVisual(key, value);
    if (widget.settings.error != null) {
      throw StateError('Preferência não salva');
    }
  }

  Future<void> applyPreset(String id) async {
    final profile = parametricFor(id, parametric);
    final values = id == 'manual' ? gains : presets[id];
    if (values == null && profile == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Choosing a preset is asking to hear it.
      widget.controller.equalizerPreamp = preamp;
      if (profile != null) {
        await widget.controller.setParametricEqualizer(true, profile);
      } else {
        await widget.controller.setEqualizer(true, values!);
        for (var i = 0; i < values.length; i++) {
          await persist(
            'eq_${PlayerController.equalizerFrequencies[i]}',
            values[i],
          );
        }
      }
      await persist('eq_preset', id);
      await persist('eq_enabled', true);
      await widget.outputs?.rememberCurrent();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Não foi possível aplicar ou salvar o preset.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> importAutoEq() async {
    if (parametric.length >= 50) {
      setState(() => error = 'Limite de 50 perfis AutoEQ.');
      return;
    }
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'AutoEQ ParametricEQ', extensions: ['txt']),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 65536) {
        throw const FormatException('O arquivo de perfil é muito grande.');
      }
      final source = await file.readAsString();
      final suggested = file.name
          .replaceAll(RegExp(r'\.txt$', caseSensitive: false), '')
          .replaceAll('ParametricEQ', '')
          .trim();
      final parsed = ParametricEqProfile.parse(
        source,
        suggested.isEmpty
            ? 'AutoEQ'
            : suggested.substring(0, suggested.length.clamp(0, 60)),
      );
      if (!mounted) return;
      final field = TextEditingController(text: parsed.name);
      String? invalid;
      final chosen = await showDialog<String>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const UiText('Importar perfil AutoEQ'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: field,
                      maxLength: 60,
                      decoration: InputDecoration(
                        labelText: ui(context, 'Nome do preset'),
                        errorText: invalid,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${uiCount(context, parsed.filters.length, 'filtro', 'filtros')} · Preamp ${parsed.effectivePreamp.toStringAsFixed(1)} dB',
                    ),
                    const SizedBox(height: 12),
                    for (final f in parsed.filters)
                      Text(
                        '${f.type} · ${f.frequency.toStringAsFixed(0)} Hz · ${f.gain.toStringAsFixed(1)} dB · Q ${f.q}',
                      ),
                    const SizedBox(height: 16),
                    const UiText(
                      'A pré-amplificação pode ser reduzida para evitar saturação. O arquivo original será preservado.',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const UiText('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final name = field.text.trim();
                  if (name.isEmpty ||
                      parametric.keys.any(
                        (n) => n.toLowerCase() == name.toLowerCase(),
                      )) {
                    update(
                      () =>
                          invalid = 'Informe um nome diferente para o perfil.',
                    );
                    return;
                  }
                  Navigator.pop(context, name);
                },
                child: const UiText('Salvar e selecionar'),
              ),
            ],
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      field.dispose();
      if (chosen == null || !mounted) return;
      final profile = ParametricEqProfile(
        chosen,
        parsed.preamp,
        parsed.filters,
      );
      await persist(
        'eq_autoeq_profiles',
        jsonEncode({
          for (final entry in parametric.entries)
            entry.key: entry.value.toJson(),
          chosen: profile.toJson(),
        }),
      );
      await applyPreset('autoeq:$chosen');
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Não foi possível importar o perfil AutoEQ.');
      }
    }
  }

  Future<void> savePreset() async {
    final field = TextEditingController();
    String? validation;
    final name = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          title: const UiText('Salvar preset'),
          content: TextField(
            controller: field,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(
              labelText: ui(context, 'Nome do preset'),
              errorText: validation,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final name = field.text.trim();
                if (name.isEmpty ||
                    custom.keys.any(
                      (key) => key.toLowerCase() == name.toLowerCase(),
                    ) ||
                    custom.length >= 50) {
                  update(
                    () => validation = name.isEmpty
                        ? 'Informe um nome.'
                        : custom.length >= 50
                        ? 'Limite de 50 presets.'
                        : 'Já existe um preset com esse nome.',
                  );
                  return;
                }
                Navigator.pop(context, name);
              },
              child: const UiText('Salvar'),
            ),
          ],
        ),
      ),
    );
    // The dialog's closing animation may still reference its text controller.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    field.dispose();
    if (name == null || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await persist('eq_presets', jsonEncode({...custom, name: gains}));
      await persist('eq_preset', 'custom:$name');
      await widget.outputs?.rememberCurrent();
    } catch (_) {
      if (mounted) setState(() => error = 'Não foi possível salvar o preset.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deletePreset() async {
    final id = selection;
    if (id.startsWith('autoeq:')) {
      final next = parametric..remove(id.substring(7));
      await applyPreset('manual');
      try {
        await persist(
          'eq_autoeq_profiles',
          jsonEncode({for (final e in next.entries) e.key: e.value.toJson()}),
        );
      } catch (_) {
        if (mounted) {
          setState(() => error = 'Não foi possível remover o preset.');
        }
      }
      return;
    }
    if (!id.startsWith('custom:')) return;
    final next = custom..remove(id.substring(7));
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await persist('eq_presets', jsonEncode(next));
      await persist('eq_preset', 'manual');
    } catch (_) {
      if (mounted) setState(() => error = 'Não foi possível remover o preset.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(String key, Object value) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final on = key == 'eq_enabled' ? value as bool : enabled;
      final next = [
        for (final f in PlayerController.equalizerFrequencies)
          key == 'eq_$f'
              ? value as double
              : widget.settings.visualNumber('eq_$f', 0),
      ];
      final profile = activeProfile;
      widget.controller.equalizerPreamp = preamp;
      if (profile != null && key == 'eq_enabled') {
        await widget.controller.setParametricEqualizer(on, profile);
      } else {
        await widget.controller.setEqualizer(on, next);
      }
      await persist(key, value);
      if (key != 'eq_enabled') await persist('eq_preset', 'manual');
      await widget.outputs?.rememberCurrent();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'O motor não conseguiu aplicar o equalizador.');
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          dragBand = null;
        });
      }
    }
  }

  Future<void> savePreamp(double value) async {
    setState(() => error = null);
    try {
      await widget.controller.setEqualizerPreamp(value);
      await persist('eq_preamp', value);
      await widget.outputs?.rememberCurrent();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'O motor não conseguiu aplicar o equalizador.');
      }
    } finally {
      if (mounted) setState(() => dragPreamp = null);
    }
  }

  String presetName(String id) => switch (id) {
    'manual' => ui(context, 'Ajuste manual'),
    _ when id.startsWith('autoeq:') => 'AutoEQ: ${id.substring(7)}',
    _ when id.startsWith('speaker:') => ui(context, id.substring(8)),
    _ when id.startsWith('custom:') => id.substring(7),
    _ when id.startsWith('builtin:') => ui(context, id.substring(8)),
    _ => id,
  };

  String decibels(double value) =>
      '${value > .04 ? '+' : ''}${uiDecimal(context, value)} dB';

  TextStyle get muted => TextStyle(
    fontSize: 13,
    height: 1.45,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  /// The output playing now and what the settings below apply to.
  Widget outputSettings() => ListenableBuilder(
    listenable: widget.outputs!,
    builder: (context, _) {
      final outputs = widget.outputs!;
      final current = outputs.current;
      final colors = Theme.of(context).colorScheme;
      final others = [
        if (outputs.automatic)
          for (final entry in outputs.bindings.entries)
            if (entry.key != current?.id && entry.value is Map)
              entry.value as Map,
      ];
      String profileOf(Map binding) => binding['enabled'] == true
          ? presetName('${binding['preset'] ?? 'manual'}')
          : ui(context, 'Sem equalização');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const UiText(
              'Um ajuste para cada saída de áudio',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: UiText(
              'Fone, caixas e outros aparelhos guardam o próprio ajuste, trocado quando a saída do sistema muda.',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            value: outputs.automatic,
            onChanged: busy
                ? null
                : (value) async {
                    setState(() => busy = true);
                    try {
                      await outputs.setAutomatic(value);
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
          ),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: .05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const MtIcon(Icons.volume_up, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current?.name ??
                                  ui(context, 'Saída não identificada'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            UiText(
                              outputs.automatic
                                  ? 'Saída atual. Os ajustes abaixo valem só para ela.'
                                  : 'Saída atual. Os ajustes abaixo valem para todas as saídas.',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  for (final other in others)
                    Padding(
                      padding: const EdgeInsets.only(left: 32, top: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${other['name'] ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              profileOf(other),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (outputs.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: UiText(
                outputs.error!,
                style: TextStyle(color: colors.error),
              ),
            ),
          const SizedBox(height: 12),
        ],
      );
    },
  );

  Widget preampRow(List<EqFilter> filters) {
    final room = activeProfile?.effectivePreamp ?? filterHeadroom(filters);
    final total = room + preamp;
    final risk = total > filterHeadroom(filters) + .05;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingSlider(
          sliderKey: const ValueKey('equalizer.preamp'),
          label: 'Pré-amplificação',
          description:
              'Aumenta ou reduz o volume deste ajuste. Use quando a saída ficar baixa ou alta demais.',
          value: preamp,
          min: -12,
          max: 12,
          divisions: 48,
          initial: 0,
          format: decibels,
          onDrag: (value) {
            setState(() => dragPreamp = value);
            // Only the gain changes, so it can follow the finger.
            widget.controller.setEqualizerPreamp(value).ignore();
          },
          onChanged: savePreamp,
        ),
        Text(
          '${uiFormat(context, 'Ganho final', 'Final gain')}: ${decibels(total)}. '
          '${ui(context, risk ? 'Trechos muito altos podem distorcer.' : 'Sem risco de distorção.')}',
          key: const ValueKey('equalizer.gain'),
          style: risk
              ? muted.copyWith(color: Theme.of(context).colorScheme.error)
              : muted,
        ),
      ],
    );
  }

  Widget faders() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        for (var i = 0; i < equalizerBands.length; i++)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 150,
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        tickMarkShape: SliderTickMarkShape.noTickMark,
                        showValueIndicator: ShowValueIndicator.never,
                      ),
                      child: Slider(
                        key: ValueKey('equalizer.band.${equalizerBands[i]}'),
                        value: shownGains[i],
                        min: -12,
                        max: 12,
                        divisions: 24,
                        semanticFormatterCallback: decibels,
                        onChanged: (value) => setState(() {
                          dragBand = i;
                          dragGain = value;
                        }),
                        onChangeEnd: (value) =>
                            change('eq_${equalizerBands[i]}', value),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${shownGains[i] > 0 ? '+' : ''}${shownGains[i].round()} dB',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  equalizerBands[i] >= 1000
                      ? '${uiDecimal(context, equalizerBands[i] / 1000)} kHz'
                      : '${equalizerBands[i]} Hz',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final profile = activeProfile;
    final filters = profile?.filters ?? bandFilters(shownGains);
    final colors = Theme.of(context).colorScheme;
    DropdownMenuItem<String> option(String id) => DropdownMenuItem(
      value: id,
      child: Text(
        presetName(id),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.outputs != null) outputSettings(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const UiText(
            'Usar o equalizador',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          value: enabled,
          onChanged: busy ? null : (v) => change('eq_enabled', v),
        ),
        PlaybackSettingField<String>(
          key: ValueKey('equalizer:$selection'),
          label: 'Ajuste',
          description: switch (selection) {
            _ when selection.startsWith('speaker:') =>
              'Curva para caixas: corta o grave que elas não reproduzem e reforça a voz e o brilho.',
            _ when profile != null => 'Curva do AutoEQ para o seu fone.',
            _ => 'Cinco bandas que você também pode mudar abaixo.',
          },
          value: selection,
          items: [
            option('manual'),
            for (final name in parametric.keys) option('autoeq:$name'),
            for (final name in custom.keys) option('custom:$name'),
            for (final name in speakerProfiles.keys) option('speaker:$name'),
            for (final name in equalizerPresets.keys) option('builtin:$name'),
          ],
          onChanged: busy
              ? null
              : (value) {
                  if (value != null) applyPreset(value);
                },
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: UiText(error!, style: TextStyle(color: colors.error)),
          ),
        const SizedBox(height: 12),
        AnimatedOpacity(
          opacity: enabled ? 1 : .45,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: .05),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 120,
                  child: CustomPaint(
                    key: const ValueKey('equalizer.curve'),
                    painter: EqualizerCurvePainter(
                      filters: filters,
                      line: colors.primary,
                      grid: colors.onSurface.withValues(alpha: .12),
                    ),
                  ),
                ),
                if (profile == null) faders(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        preampRow(filters),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton.icon(
              onPressed: busy ? null : importAutoEq,
              icon: const MtIcon(Icons.file_open),
              label: const UiText('Importar AutoEQ'),
            ),
            if (profile == null)
              TextButton.icon(
                onPressed: busy ? null : savePreset,
                icon: const MtIcon(Icons.save),
                label: const UiText('Salvar preset'),
              ),
            if (selection.startsWith('custom:') ||
                selection.startsWith('autoeq:'))
              TextButton.icon(
                onPressed: busy ? null : deletePreset,
                icon: const MtIcon(Icons.delete_outline),
                label: const UiText('Excluir preset'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Response of the equalizer from 20 Hz to 20 kHz, 15 dB each way.
class EqualizerCurvePainter extends CustomPainter {
  EqualizerCurvePainter({
    required this.filters,
    required this.line,
    required this.grid,
  }) : signature = filters.map((f) => f.native).join('|');
  final List<EqFilter> filters;
  final Color line, grid;
  final String signature;

  @override
  void paint(Canvas canvas, Size size) {
    const reach = 15.0;
    double y(double db) =>
        size.height / 2 - (db.clamp(-reach, reach) / reach) * size.height / 2;
    final guide = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final db in const [-10.0, 0.0, 10.0]) {
      canvas.drawLine(Offset(0, y(db)), Offset(size.width, y(db)), guide);
    }
    for (final hz in const [100, 1000, 10000]) {
      final x = math.log(hz / 20) / math.log(1000) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), guide);
    }
    final path = Path();
    const steps = 160;
    for (var i = 0; i <= steps; i++) {
      final hz = (20 * math.pow(1000, i / steps)).toDouble();
      final point = Offset(
        i / steps * size.width,
        y(filterResponse(filters, hz)),
      );
      i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      Path.from(path)
        ..lineTo(size.width, size.height / 2)
        ..lineTo(0, size.height / 2)
        ..close(),
      Paint()..color = line.withValues(alpha: .16),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(EqualizerCurvePainter old) =>
      old.signature != signature || old.line != line || old.grid != grid;
}
