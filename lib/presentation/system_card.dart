import 'dart:io';

import 'package:flutter/material.dart';

import '../platform/system_start.dart';
import 'design_icon.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'vivid_dialog.dart';

/// What the app does with the system. Everything starts off, and the state is
/// the one the system has, not a copy.
class SystemCard extends StatefulWidget {
  const SystemCard({super.key, this.system});
  final SystemIntegration? system;

  static String get name => Platform.isWindows
      ? 'Windows'
      : Platform.isMacOS
      ? 'macOS'
      : 'Ubuntu';
  static String title(BuildContext context) =>
      uiFormat(context, 'Com o $name', 'With $name');

  @override
  State<SystemCard> createState() => _SystemCardState();
}

class _SystemCardState extends State<SystemCard> {
  late final system = widget.system ?? SystemIntegration();
  SystemStart state = (enabled: false, tray: false);
  bool busy = true;

  @override
  void initState() {
    super.initState();
    read();
  }

  Future<void> read() async {
    final value = await system.read();
    if (mounted) {
      setState(() {
        state = value;
        busy = false;
      });
    }
  }

  Future<void> change(SystemStart value) async {
    setState(() {
      busy = true;
      state = value;
    });
    var failed = false;
    try {
      await system.write(value);
    } catch (_) {
      failed = true;
    }
    await read();
    if (failed) refused();
  }

  void refused() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      Notice.error(
        content: UiText(
          uiFormat(
            context,
            'O ${SystemCard.name} não aceitou a mudança.',
            '${SystemCard.name} did not accept the change.',
          ),
        ),
      ),
    );
  }

  Future<void> openMusic() async {
    try {
      await system.openMusicFiles();
      if (!mounted || system.system == 'windows') return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        Notice(
          content: UiText(
            uiFormat(
              context,
              'As músicas agora abrem com o Music Time.',
              'Music files now open with Music Time.',
            ),
          ),
        ),
      );
    } catch (_) {
      refused();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = SystemCard.name;
    final windows = system.system == 'windows';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('system.start'),
          contentPadding: EdgeInsets.zero,
          title: UiText(
            uiFormat(context, 'Iniciar com o $name', 'Start with $name'),
          ),
          subtitle: UiText(
            uiFormat(
              context,
              'O app abre quando você liga o computador.',
              'The app opens when you turn the computer on.',
            ),
          ),
          value: state.enabled,
          onChanged: busy
              ? null
              : (value) => change((enabled: value, tray: value && state.tray)),
        ),
        if (system.hasTray)
          SwitchListTile(
            key: const ValueKey('system.tray'),
            contentPadding: EdgeInsets.zero,
            title: UiText(
              uiFormat(context, 'Começar na bandeja', 'Start in the tray'),
            ),
            subtitle: UiText(
              uiFormat(
                context,
                'Sem abrir a janela. O ícone fica ao lado do relógio.',
                'Without opening the window. The icon stays beside the clock.',
              ),
            ),
            value: state.enabled && state.tray,
            onChanged: busy || !state.enabled
                ? null
                : (value) => change((enabled: true, tray: value)),
          ),
        if (system.choosesDefault)
          SettingRow(
            label: uiFormat(
              context,
              'Abrir músicas com o Music Time',
              'Open music with Music Time',
            ),
            description: windows
                ? uiFormat(
                    context,
                    'O Windows pede que você escolha o app padrão na tela dele.',
                    'Windows asks you to choose the default app on its own screen.',
                  )
                : uiFormat(
                    context,
                    'O Music Time vira o player padrão de MP3, FLAC, M4A, OGG, OPUS e WAV.',
                    'Music Time becomes the default player for MP3, FLAC, M4A, OGG, OPUS and WAV.',
                  ),
            controlWidth: 220,
            control: OutlinedButton.icon(
              key: const ValueKey('system.files'),
              onPressed: openMusic,
              icon: MtIcon(windows ? Icons.open_in_new : Icons.check, size: 18),
              label: UiText(
                windows
                    ? uiFormat(context, 'Escolher no Windows', 'Choose in Windows')
                    : uiFormat(context, 'Usar o Music Time', 'Use Music Time'),
              ),
            ),
          ),
      ],
    );
  }
}
