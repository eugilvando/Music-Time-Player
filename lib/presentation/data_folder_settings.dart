import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui_language.dart';

/// Shows where the database and the app files are kept and opens that folder.
class DataFolderSettings extends StatefulWidget {
  const DataFolderSettings({super.key, this.directory});

  /// Replaces the system folder, for tests.
  final Future<Directory> Function()? directory;

  @override
  State<DataFolderSettings> createState() => _DataFolderSettingsState();
}

class _DataFolderSettingsState extends State<DataFolderSettings> {
  String? folder;
  String? message;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final directory = await (widget.directory ?? getApplicationSupportDirectory)();
      if (mounted) setState(() => folder = directory.path);
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Não foi possível localizar a pasta dos dados.');
      }
    }
  }

  Future<void> open() async {
    final path = folder;
    if (path == null) return;
    final opened = await launchUrl(Uri.directory(path));
    if (mounted && !opened) {
      setState(() => message = 'Não foi possível abrir a pasta. Copie o caminho e abra no gerenciador de arquivos.');
    }
  }

  Future<void> copy() async {
    final path = folder;
    if (path == null) return;
    await Clipboard.setData(ClipboardData(text: path));
    if (mounted) setState(() => message = 'Caminho copiado.');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const UiText(
        'Aqui ficam o banco de dados, as capas e os arquivos do app. Feche o Music Time antes de mexer nesses arquivos.',
      ),
      const SizedBox(height: 12),
      if (folder != null)
        SelectableText(
          folder!,
          key: const ValueKey('data.folder.path'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      if (message != null) ...[
        const SizedBox(height: 8),
        UiText(message!),
      ],
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(
            key: const ValueKey('data.folder.open'),
            onPressed: folder == null ? null : open,
            child: const UiText('Abrir pasta'),
          ),
          OutlinedButton(
            key: const ValueKey('data.folder.copy'),
            onPressed: folder == null ? null : copy,
            child: const UiText('Copiar caminho'),
          ),
        ],
      ),
    ],
  );
}
