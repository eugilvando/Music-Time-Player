import 'dart:async';
import 'dart:convert';

import 'design_icon.dart';
import 'settings_card.dart';
import 'brainz_settings.dart';
import 'settings_controls.dart';
import 'ui_language.dart';
import 'additional_source_settings.dart';
import '../sources/additional_sources.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:file_selector/file_selector.dart';

import '../sources/provider_connections.dart';
import '../sources/microsoft_auth.dart' show openSystemBrowser;
import '../library/lastfm_profile.dart';
import '../library/lastfm_export.dart';
import 'playlist_import_review.dart';

class ProviderSettingsPage extends StatefulWidget {
  const ProviderSettingsPage({
    super.key,
    required this.providers,
    required this.onImported,
    required this.onlyMicrosoft,
    this.localSources,
    this.onAddFolder,
    this.onAddFiles,
    this.sourceOnly = false,
    this.shrinkWrap = false,
  });
  final VoidCallback? onAddFolder, onAddFiles;
  final Widget? localSources;
  final ProviderConnections providers;
  final VoidCallback onImported;
  final bool onlyMicrosoft;
  final bool sourceOnly;
  final bool shrinkWrap;
  @override
  State<ProviderSettingsPage> createState() => _ProviderSettingsPageState();
}

class _ProviderSettingsPageState extends State<ProviderSettingsPage> {
  bool addingMicrosoft = false;
  final clientId = TextEditingController();
  final apiKey = TextEditingController(), secret = TextEditingController();
  final lastfmUser = TextEditingController();
  String syncDate(Object? value) {
    final date = DateTime.tryParse(value is String ? value : '')?.toLocal();
    if (date == null) return ui(context, 'Data indisponível');
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} ${ui(context, 'às')} ${two(date.hour)}:${two(date.minute)}';
  }

  @override
  void initState() {
    super.initState();
    lastfmUser.text =
        widget.providers.preferences.getString('lastfm.profile_user') ?? '';
    if (!widget.sourceOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.providers.run(widget.providers.refreshStatus);
      });
    }
  }

  @override
  void dispose() {
    apiKey.dispose();
    clientId.dispose();
    secret.dispose();
    lastfmUser.dispose();
    super.dispose();
  }

  Future<void> chooseFolder([
    Map<String, dynamic>? current,
    List<Map<String, dynamic>> ancestors = const [],
    bool adding = false,
  ]) async {
    List<Map<String, dynamic>> folders = [];
    await widget.providers.run(() async {
      folders = await widget.providers.folders(
        itemId: current?['id'] as String?,
      );
    });
    if (!mounted || widget.providers.error != null) return;
    final location = current == null
        ? 'Raiz do OneDrive'
        : ProviderConnections.folderCatalogPath(current)
              .split(':')
              .skip(1)
              .join(':');
    for (final folder in folders) {
      folder['catalogPath'] =
          '${current == null ? "/drive/root:" : ProviderConnections.folderCatalogPath(current)}/${folder['name']}';
    }
    final result = await showDialog<Object>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Selecionar pasta musical'),
        content: SizedBox(
          width: 480,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiText(
                'Selecionada: ${uiSourceFolder(context, widget.providers.selectedFolderLabel)}',
              ),
              const SizedBox(height: 12),
              UiText('Navegando: ${uiSourceFolder(context, location)}'),
              const UiText(
                'Só arquivos de áudio desta pasta e de suas subpastas.',
              ),
              const Divider(),
              Expanded(
                child: folders.isEmpty
                    ? const Center(
                        child: UiText('Esta pasta não contém subpastas.'),
                      )
                    : ListView.builder(
                        itemCount: folders.length,
                        itemBuilder: (context, index) => ListTile(
                          selected: widget.providers.folderIsSelected(
                            folders[index],
                          ),
                          leading: MtIcon(
                            widget.providers.folderIsSelected(folders[index])
                                ? Icons.check_circle
                                : widget.providers.folderIsIncluded(
                                    folders[index],
                                  )
                                ? Icons.check_circle_outline
                                : Icons.folder,
                          ),
                          title: Text(folders[index]['name'] as String),
                          subtitle:
                              widget.providers.folderIsSelected(folders[index])
                              ? const UiText('Pasta selecionada')
                              : widget.providers.folderIsIncluded(
                                  folders[index],
                                )
                              ? const UiText('Subpasta incluída na seleção')
                              : null,
                          trailing: const MtIcon(Icons.chevron_right),
                          onTap: () => Navigator.pop(context, folders[index]),
                        ),
                      ),
              ),
            ],
          ),
        ),
        actions: [
          if (current != null)
            TextButton(
              onPressed: () => Navigator.pop(context, 'back'),
              child: const UiText('Voltar'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            // Adding a folder needs a real folder, not the whole account.
            onPressed: adding && current == null
                ? null
                : () => Navigator.pop(context, 'selected'),
            child: UiText(
              adding
                  ? 'Adicionar esta pasta'
                  : current == null
                  ? 'Selecionar todas as pastas'
                  : 'Selecionar esta pasta',
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (result == 'selected') {
      if (adding && current != null) {
        await widget.providers.run(
          () => widget.providers.addMicrosoftFolder(current),
        );
      } else {
        await widget.providers.run(
          () => widget.providers.selectFolder(current),
        );
      }
    } else if (result == 'back') {
      await chooseFolder(
        ancestors.isEmpty ? null : ancestors.last,
        ancestors.isEmpty
            ? const []
            : ancestors.sublist(0, ancestors.length - 1),
        adding,
      );
    } else if (result is Map<String, dynamic>) {
      await chooseFolder(
        result,
        [...ancestors, if (current != null) current],
        adding,
      );
    }
  }

  Future<void> showOutbox() async {
    final rows = await widget.providers.store.scrobbleStatus();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Envios Last.fm'),
        content: SizedBox(
          width: 520,
          height: 360,
          child: rows.isEmpty
              ? const Center(child: UiText('Nenhum envio registrado.'))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) => ListTile(
                    title: Text(
                      '${rows[index]['title']} • ${rows[index]['artist']}',
                    ),
                    subtitle: Text(
                      '${rows[index]['status']} • ${rows[index]['error'] ?? ''}',
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> connect() async {
    final p = widget.providers;
    await p.connectMicrosoft(useCode: false);
    if (!mounted || p.error != null || !p.microsoftConnected) return;
    await p.checkMicrosoftDrive();
    if (mounted && p.error == null) await chooseFolder();
  }

  Future<void> renameSource() async {
    final controller = TextEditingController(
      text: widget.providers.microsoftSourceLabel,
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        title: const UiText('Nome da fonte OneDrive'),
        content: TextField(
          controller: controller,
          maxLength: 80,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const UiText('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && mounted) {
      await widget.providers.run(
        () => widget.providers.renameMicrosoftSource(value),
      );
    }
  }

  Widget microsoftContent() {
    final p = widget.providers;
    final colors = Theme.of(context).colorScheme;
    final pill = OutlinedButton.styleFrom(
      shape: const StadiumBorder(),
      side: BorderSide(color: colors.outline),
      foregroundColor: colors.onSurface,
    );
    final danger = OutlinedButton.styleFrom(
      shape: const StadiumBorder(),
      side: BorderSide(color: colors.error),
      foregroundColor: colors.error,
    );
    Widget detail(String title, String value) => SizedBox(
      width: 170,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            title,
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    final summaryData = p.syncSummary;
    // 4.0 design: the source opens into a card with its details first.
    return Material(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiText(
          p.microsoftConnected
              ? 'Conta OneDrive conectada'
              : 'Conecte seu OneDrive pessoal',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 16,
          runSpacing: 14,
          children: [
            detail('Tipo', 'OneDrive'),
            detail(
              'Status',
              ui(
                context,
                p.microsoftConnected
                    ? 'OneDrive conectado'
                    : p.microsoftLoginPending
                    ? 'Aguardando autorização'
                    : 'OneDrive desconectado',
              ),
            ),
            detail(
              'Última sincronização',
              summaryData == null ? '—' : syncDate(summaryData['completedAt']),
            ),
            detail('Músicas', '${summaryData?['total'] ?? '—'}'),
          ],
        ),
        const SizedBox(height: 16),
        const SizedBox(height: 12),
        if (!p.microsoftConnected)
          const UiText(
            'Entre na sua conta Microsoft pelo navegador e autorize o acesso às músicas. Depois, escolha a pasta musical. A conexão será concluída automaticamente no Music Time.',
          ),
        if (!p.microsoftConfigured)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: UiText(
              'O login Microsoft ainda precisa ser configurado nesta instalação do Music Time.',
            ),
          ),
        ExpansionTile(
          title: const UiText('Avançado'),
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          childrenPadding: const EdgeInsets.only(bottom: 16),
          children: [
            TextField(
              controller: clientId,
              decoration: InputDecoration(
                labelText: ui(context, 'Client ID público do Music Time'),
                helperText: ui(
                  context,
                  'Registro Microsoft de aplicativo desktop. Não use senha ou segredo.',
                ),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              onPressed: p.busy || p.anyMicrosoftLoginPending
                  ? null
                  : () async {
                      if (!p.microsoftConfigured) {
                        await p.run(() => p.configure(clientId.text, '', ''));
                        if (p.error != null || !p.microsoftConfigured) return;
                      }
                      await connect();
                    },
              icon: const MtIcon(Icons.login),
              label: const UiText('Conectar pelo navegador'),
            ),
            OutlinedButton(
              style: danger,
              onPressed:
                  p.busy ||
                      (!p.microsoftConnected &&
                          !p.microsoftFolderSelected &&
                          p.sourceId == 'legacy')
                  ? null
                  : () async {
                      if (!await confirmSourceRemoval(context)) return;
                      try {
                        await p.removeMicrosoftSource();
                        widget.onImported();
                      } catch (failure) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: UiText(
                                failure is StateError
                                    ? failure.message.toString()
                                    : 'Source unavailable. Check its status and retry.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: const UiText('Remover fonte'),
            ),
            OutlinedButton.icon(
              style: pill,
              onPressed: p.busy ? null : renameSource,
              icon: const MtIcon(Icons.edit),
              label: const UiText('Renomear fonte'),
            ),
          ],
        ),
        if (p.microsoftLoginPending)
          TextButton(
            onPressed: p.cancelMicrosoftLogin,
            child: const UiText('Cancelar conexão'),
          ),
        if (p.microsoftLoginPending)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: UiText('Aguardando autorização no navegador…'),
          ),
        const Divider(height: 40),
        const UiText(
          'Pasta musical',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const UiText('Mostrar esta fonte na biblioteca'),
          subtitle: const UiText(
            'Ocultar não remove músicas, playlists ou downloads.',
          ),
          value: p.microsoftVisible,
          onChanged: p.busy
              ? null
              : (value) => p.run(() async {
                  await p.setMicrosoftVisible(value);
                  widget.onImported();
                }),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              MtIcon(Icons.folder, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText(
                  uiSourceFolder(context, p.selectedFolderLabel),
                ),
              ),
            ],
          ),
        ),
        // More folders of the same OneDrive, synchronized together.
        for (final extra in p.microsoftExtraFolders)
          Container(
            key: ValueKey('onedrive.folder.${extra.id}'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                MtIcon(Icons.folder, size: 18, color: colors.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    uiSourceFolder(
                      context,
                      extra.path.substring(extra.path.indexOf(':') + 1),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: ui(context, 'Remover pasta'),
                  onPressed: p.busy
                      ? null
                      : () async {
                          if (!await confirmSourceRemoval(context)) return;
                          await p.run(() => p.removeMicrosoftFolder(extra.id));
                          widget.onImported();
                        },
                  icon: const MtIcon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('onedrive.folder.add'),
              style: pill,
              onPressed:
                  p.busy || !p.microsoftConnected || !p.microsoftFolderSelected
                  ? null
                  : () => chooseFolder(null, const [], true),
              icon: const MtIcon(Icons.add),
              label: const UiText('Adicionar pasta'),
            ),
            OutlinedButton.icon(
              style: pill,
              onPressed: p.busy || !p.microsoftConnected ? null : chooseFolder,
              icon: const MtIcon(Icons.folder),
              label: const UiText('Escolher pasta'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(shape: const StadiumBorder()),
              onPressed:
                  p.busy || !p.microsoftConnected || !p.microsoftFolderSelected
                  ? null
                  : () async {
                      await p.importMicrosoft();
                      if (p.error == null) widget.onImported();
                    },
              icon: const MtIcon(Icons.sync),
              label: const UiText('Sincronizar músicas'),
            ),
            if (p.microsoftConnected)
              OutlinedButton.icon(
                style: pill,
                onPressed: p.busy ? null : p.checkMicrosoftConnection,
                icon: const MtIcon(Icons.cloud_done),
                label: const UiText('Verificar conexão, pasta e leitura'),
              ),
          ],
        ),
        if (p.microsoftChecks.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final check in p.microsoftChecks)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: UiText(check),
            ),
          if (p.microsoftCheckedAt != null)
            Text(syncDate(p.microsoftCheckedAt!.toIso8601String())),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 16),
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: Border(),
          collapsedShape: Border(),
          title: UiText('Como funciona esta fonte'),
          children: [
            UiText(
              'Desconectar só encerra o acesso a esta conta. A biblioteca e os downloads continuam.',
            ),
            SizedBox(height: 12),
            UiText(
              'Inclui as subpastas. Lê só as informações e a capa de cada arquivo, sem baixar a música inteira.',
            ),
          ],
        ),
        if (p.syncingMicrosoft) ...[
          const LinearProgressIndicator(),
          Text(
            uiFormat(
              context,
              '${p.cancelSync ? "Cancelando" : "Sincronizando"}: ${p.syncPages} páginas, ${p.syncExamined} itens examinados, ${p.imported} músicas processadas.',
              '${p.cancelSync ? "Cancelling" : "Synchronizing"}: ${p.syncPages} pages, ${p.syncExamined} items checked, ${p.imported} tracks processed.',
            ),
          ),
          Text(
            uiFormat(
              context,
              'Tags embutidas: ${p.syncTagsRead}; sem leitura embutida: ${p.syncTagsSkipped}.',
              'Embedded tags: ${p.syncTagsRead}; metadata fallback: ${p.syncTagsSkipped}.',
            ),
          ),
          if (p.syncProgressEstimate case final estimate?)
            Text(
              uiFormat(
                context,
                'Cerca de ${estimate.perMinute} músicas por minuto${estimate.remaining == null ? '' : '; faltam cerca de ${estimate.remaining!.inMinutes + 1} min, com base na última sincronização'}.',
                'About ${estimate.perMinute} tracks per minute${estimate.remaining == null ? '' : '; about ${estimate.remaining!.inMinutes + 1} min left, based on the last synchronization'}.',
              ),
            ),
          if (p.syncCurrentFile.isNotEmpty)
            Text(
              uiFormat(
                context,
                'Lendo metadados: ${p.syncCurrentFile}',
                'Reading metadata: ${p.syncCurrentFile}',
              ),
            ),
          TextButton(
            onPressed: p.cancelSync ? null : p.cancelMicrosoftSync,
            child: const UiText('Cancelar sincronização'),
          ),
        ],
        if (p.syncStatus == 'failed')
          const UiText(
            'A sincronização parou por um erro. Tente novamente. Abaixo está o resumo da última que terminou.',
          ),
        if (p.syncStatus == 'cancelled')
          const UiText(
            'Sincronização cancelada. Parte das faixas pode ter entrado; sincronize de novo para terminar.',
          ),
        if (!p.syncingMicrosoft &&
            (p.syncStatus == 'failed' || p.syncStatus == 'cancelled'))
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('sync.retry'),
              onPressed: p.busy ? null : p.importMicrosoft,
              icon: const MtIcon(Icons.refresh),
              label: const UiText('Tentar sincronizar novamente'),
            ),
          ),
        if (p.syncSummary case final summary?) ...[
          const Divider(height: 40),
          Text(
            uiFormat(
              context,
              'Última sincronização concluída',
              'Last completed synchronization',
            ),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text('${summary['folder']} · ${syncDate(summary['completedAt'])}'),
          const SizedBox(height: 20),
          Wrap(
            spacing: 16,
            runSpacing: 14,
            children: [
              for (final entry in <String, Object?>{
                'Faixas no catálogo': summary['total'],
                'Faixas processadas': summary['processed'],
                'Com capa': summary['covers'],
                'Sem capa': summary['covers'] is int
                    ? (summary['total'] as int) - (summary['covers'] as int)
                    : null,
              }.entries)
                if (entry.value != null) detail(entry.key, '${entry.value}'),
            ],
          ),
          const SizedBox(height: 16),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            title: const UiText('Detalhes dos metadados'),
            children: [
              ListTile(
                title: const UiText('Tags embutidas'),
                trailing: Text('${summary['tagsRead'] ?? '—'}'),
              ),
              ListTile(
                title: const UiText('Metadados do serviço ou catálogo'),
                trailing: Text('${summary['tagsSkipped'] ?? '—'}'),
              ),
              ListTile(
                title: const UiText('Sem artista identificado'),
                trailing: Text('${summary['unknownArtists'] ?? '—'}'),
              ),
              ListTile(
                title: const UiText('Sem álbum informado'),
                trailing: Text('${summary['unknownAlbums'] ?? '—'}'),
              ),
            ],
          ),
        ],
      ],
    ),
    ),
    );
  }

  Future<void> importLastfmProfile(bool loved) async {
    final p = widget.providers;
    await p.run(() async {
      await p.configure('', apiKey.text, secret.text);
      final api = await p.lastfm();
      final remote = await api.profileTracks(lastfmUser.text, loved: loved);
      final tracks = await p.store.loadTracks(
        includeCovers: false,
        includeHidden: true,
      );
      final report = await compute(matchLastFmProfile, (remote, tracks));
      if (!mounted) return;
      if (report.entries.isEmpty) {
        throw StateError('Nenhuma faixa retornada pelo Last.fm');
      }
      if (report.unresolved > 0) {
        final accepted = await showDialog<List<String>>(
          context: context,
          builder: (_) => PlaylistImportReview(report: report, tracks: tracks),
        );
        if (accepted == null || !mounted) return;
      }
      if (report.ids.isEmpty) return;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          title: const UiText('Importar dados do Last.fm?'),
          content: Text(
            loved
                ? uiFormat(
                    context,
                    '${report.ids.toSet().length} faixas serão adicionadas aos favoritos locais. Seus favoritos existentes serão preservados.',
                    '${report.ids.toSet().length} tracks will be added to your local favorites. Existing favorites are preserved.',
                  )
                : uiFormat(
                    context,
                    '${report.ids.length} reproduções serão salvas na playlist Last.fm — Últimas tocadas, da mais recente para a mais antiga. Não altera histórico, contagem local nem envia scrobbles.',
                    '${report.ids.length} recent plays will be saved as a playlist, newest first. Local history and play counts are preserved; no scrobbles are sent.',
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const UiText('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const UiText('Importar'),
            ),
          ],
        ),
      );
      if (accepted != true) return;
      if (loved) {
        await p.store.setFavorites(report.ids, true);
      } else {
        await p.store.importPlaylist('Last.fm — Últimas tocadas', report.ids);
      }
      await p.preferences.setString(
        'lastfm.profile_user',
        lastfmUser.text.trim(),
      );
      widget.onImported();
    });
  }

  Widget lastfmContent() {
    final p = widget.providers;
    final pro = p.lastfmPro;
    final notice =
        !pro && !(p.preferences.getBool('lastfm.free_notice_seen') ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiText('Last.fm', style: Theme.of(context).textTheme.titleLarge),
        if (notice) lastfmNotice(p),
        ...lastfmConnection(p),
        if (!pro) ...[
          ...lastfmSending(p),
          const Divider(height: 40),
          UiText(
            'Requer Last.fm Pro',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const UiText(
            'Disponível quando a opção de conta Pro estiver ativada em Avançado.',
          ),
        ],
        ...lastfmFavorites(p),
        ...lastfmProfileData(p),
        if (pro) ...lastfmSending(p),
        ...lastfmSaved(p),
        ...lastfmAdvanced(p),
      ],
    );
  }

  Widget lastfmNotice(ProviderConnections p) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Container(
      key: const ValueKey('lastfm.free_notice'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiText(
            'Desde dezembro de 2026, contas grátis do Last.fm permitem conectar, enviar a música atual e fazer scrobbling. Os outros recursos exigem Pro, e os dados já salvos continuam no app.',
          ),
          TextButton(
            onPressed: () async {
              await p.preferences.setBool('lastfm.free_notice_seen', true);
              if (mounted) setState(() {});
            },
            child: const UiText('Entendi'),
          ),
          if (p.listenBrainz.user.isNotEmpty && !p.listenBrainzRecommendations)
            FilledButton(
              key: const ValueKey('lastfm.use_listenbrainz'),
              onPressed: p.busy
                  ? null
                  : () => p.run(() async {
                      await p.preferences.setBool(
                        'listenbrainz.recommendations',
                        true,
                      );
                    }),
              child: const UiText('Usar recomendações do ListenBrainz'),
            ),
        ],
      ),
    ),
  );

  List<Widget> lastfmSaved(ProviderConnections p) => [
    const Divider(height: 40),
    UiText(
      'Dados salvos do Last.fm',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    const UiText(
      'Exporta em CSV os favoritos, recentes, rankings, relatórios e artistas relacionados guardados neste computador, sem chaves nem sessões. O backup do app não inclui esses dados.',
    ),
    const SizedBox(height: 8),
    OutlinedButton(
      onPressed: p.busy ? null : exportLastfmData,
      child: const UiText('Exportar dados salvos do Last.fm'),
    ),
  ];

  Future<void> exportLastfmData() async {
    final p = widget.providers;
    String? message;
    await p.run(() async {
      final data = await lastfmSavedData(p.store);
      if (data.rows == 0) {
        message = 'Não há dados salvos do Last.fm para exportar.';
        return;
      }
      final location = await getSaveLocation(
        suggestedName: 'MusicTime-Lastfm.csv',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'CSV', extensions: ['csv']),
        ],
      );
      if (location == null) return;
      await XFile.fromData(
        utf8.encode(data.csv),
        mimeType: 'text/csv',
      ).saveTo(location.path);
      message = 'Dados do Last.fm exportados.';
    });
    if (mounted && message != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: UiText(message!)),
      );
    }
  }

  List<Widget> lastfmConnection(ProviderConnections p) => [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: UiText(
        'Conexão',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    ),
    Wrap(
      spacing: 8,
      children: [
        FilledButton(
          onPressed: p.busy
              ? null
              : () async {
                  await p.run(
                    () => p.configure('', apiKey.text, secret.text),
                  );
                  if (p.error == null) await p.beginLastfm();
                },
          child: const UiText('Autorizar Last.fm'),
        ),
        TextButton(
          onPressed: p.busy || p.pendingLastfmToken == null
              ? null
              : p.finishLastfm,
          child: const UiText('Concluir após autorizar no navegador'),
        ),
        TextButton(
          onPressed: p.busy || !p.lastfmConnected
              ? null
              : p.disconnectLastfm,
          child: const UiText('Desconectar'),
        ),
      ],
    ),
    UiText(
      p.lastfmConnected
          ? 'Sessão Last.fm salva no cofre'
          : 'Last.fm desconectado',
    ),
  ];

  List<Widget> lastfmFavorites(ProviderConnections p) => [
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const UiText('Enviar novos favoritos ao Last.fm'),
      subtitle: const UiText(
        'Ao favoritar uma faixa no app, marcar também no Last.fm conectado. Desfavoritar no app não remove o favorito no Last.fm.',
      ),
      value:
          p.lastfmPro &&
          (p.preferences.getBool('lastfm.sync_favorites') ?? true),
      onChanged: !p.lastfmPro
          ? null
          : (value) async {
              await p.preferences.setBool('lastfm.sync_favorites', value);
              if (value) unawaited(p.favoriteSync.flush());
              if (mounted) setState(() {});
            },
    ),
    UiText(
      p.lastfmPro
          ? p.favoriteSync.status
          : 'Favoritos pendentes continuam salvos no app.',
    ),
  ];

  List<Widget> lastfmProfileData(ProviderConnections p) => [
    const Divider(height: 40),
    UiText(
      'Dados do perfil',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    SettingRow(
      label: 'Usuário Last.fm',
      description:
          'Importe favoritos e até 200 reproduções recentes usando a chave da API e seu nome de usuário. Não exige conexão para scrobbling; perfis privados podem restringir a consulta.',
      controlWidth: 240,
      control: TextField(
        controller: lastfmUser,
        enabled: p.lastfmPro,
        decoration: InputDecoration(
          hintText: ui(context, 'Usuário Last.fm'),
          isDense: true,
        ),
      ),
    ),
    const Divider(height: 40),
    UiText(
      'Atualização dos dados',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const UiText('Atualizar ao abrir o app'),
      subtitle: const UiText(
        'Favoritos, recentes e rankings ficam disponíveis para consulta. A importação para favoritos e playlists continua separada.',
      ),
      value: p.lastfmPro && p.profileIndex.automatic,
      onChanged: !p.lastfmPro
          ? null
          : (value) async {
              await p.preferences.setBool('lastfm.index_auto', value);
              await p.preferences.setString(
                'lastfm.profile_user',
                lastfmUser.text.trim(),
              );
              p.profileIndex.schedule();
            },
    ),
    SettingRow(
      label: 'Atraso após iniciar',
      control: MtStepper(
        keyPrefix: 'lastfm.delay',
        label: '${p.profileIndex.delaySeconds} s',
        onMinus: !p.lastfmPro || p.profileIndex.delaySeconds <= 10
            ? null
            : () async {
                await p.preferences.setInt(
                  'lastfm.index_delay_seconds',
                  p.profileIndex.delaySeconds - 10,
                );
                p.profileIndex.schedule();
                if (mounted) setState(() {});
              },
        onPlus: !p.lastfmPro || p.profileIndex.delaySeconds >= 300
            ? null
            : () async {
                await p.preferences.setInt(
                  'lastfm.index_delay_seconds',
                  p.profileIndex.delaySeconds + 10,
                );
                p.profileIndex.schedule();
                if (mounted) setState(() {});
              },
      ),
    ),
    UiText(p.profileIndex.status),
    if (p.profileIndex.updatedAt != null)
      Text(
        uiFormat(
          context,
          'Atualizado em ${p.profileIndex.updatedAt!.toLocal()}',
          'Updated ${p.profileIndex.updatedAt!.toLocal()}',
        ),
      ),
    if (p.profileIndex.counts.isNotEmpty)
      Text(
        uiFormat(
          context,
          '${p.profileIndex.counts['loved'] ?? 0} favoritos • ${p.profileIndex.counts['recent'] ?? 0} recentes • ${p.profileIndex.counts['overall'] ?? 0} mais ouvidas • ${p.profileIndex.counts['1month'] ?? 0} no último mês',
          '${p.profileIndex.counts['loved'] ?? 0} loved tracks • ${p.profileIndex.counts['recent'] ?? 0} recent plays • ${p.profileIndex.counts['overall'] ?? 0} top tracks • ${p.profileIndex.counts['1month'] ?? 0} last month',
        ),
      ),
    TextButton.icon(
      icon: const MtIcon(Icons.sync),
      label: UiText(
        p.profileIndex.running
            ? 'Atualizando dados'
            : 'Atualizar agora',
      ),
      onPressed: !p.lastfmPro || p.profileIndex.running || p.busy
          ? null
          : () async {
              await p.run(() async {
                await p.configure('', apiKey.text, secret.text);
                await p.preferences.setString(
                  'lastfm.profile_user',
                  lastfmUser.text.trim(),
                );
              });
              if (p.error == null) await p.profileIndex.refresh();
            },
    ),
    const Divider(height: 40),
    UiText(
      'Importação',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    Wrap(
      spacing: 8,
      children: [
        OutlinedButton(
          onPressed: !p.lastfmPro || p.busy
              ? null
              : () => importLastfmProfile(true),
          child: const UiText('Importar favoritos'),
        ),
        OutlinedButton(
          onPressed: !p.lastfmPro || p.busy
              ? null
              : () => importLastfmProfile(false),
          child: const UiText('Importar últimas tocadas'),
        ),
      ],
    ),
  ];

  List<Widget> lastfmSending(ProviderConnections p) => [
    const Divider(height: 40),
    UiText(
      'Scrobbling',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const UiText('Mostrar o que está tocando'),
      value: p.preferences.getBool('lastfm.now_playing') ?? false,
      onChanged: p.busy
          ? null
          : (value) => p.run(() async {
              await p.preferences.setBool('lastfm.now_playing', value);
            }),
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const UiText('Ativar scrobbling'),
      subtitle: const UiText(
        'Envia o que você ouve, inclusive o que ficou na fila sem internet.',
      ),
      value: p.preferences.getBool('lastfm.scrobbling') ?? false,
      onChanged: p.busy
          ? null
          : (value) => p.run(() async {
              await p.preferences.setBool('lastfm.scrobbling', value);
            }),
    ),
    const Divider(height: 40),
    UiText(
      'Pendências',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
    Wrap(
      spacing: 8,
      children: [
        TextButton(
          onPressed: showOutbox,
          child: const UiText('Ver fila de envios'),
        ),
        TextButton(
          onPressed: p.busy ? null : p.flushScrobbles,
          child: const UiText('Enviar pendentes'),
        ),
      ],
    ),
  ];

  List<Widget> lastfmAdvanced(ProviderConnections p) => [
    const Divider(height: 40),
    ExpansionTile(
      title: const UiText('Avançado'),
      childrenPadding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const UiText('Minha conta Last.fm é Pro'),
          subtitle: const UiText(
            'Ative somente se sua conta tiver a assinatura Pro. O app não consegue verificar o tipo da conta.',
          ),
          value: p.lastfmPro,
          onChanged: p.busy
              ? null
              : (value) => p.run(() => p.setLastfmPro(value)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const MtIcon(Icons.open_in_new),
              label: const UiText('Obter chave da API Last.fm'),
              onPressed: p.busy
                  ? null
                  : () => p.run(() async {
                      if (!await openSystemBrowser(
                        Uri.parse('https://www.last.fm/api/account/create'),
                      )) {
                        throw StateError('Navegador indisponível');
                      }
                    }),
            ),
            TextButton(
              onPressed: p.busy
                  ? null
                  : () => p.run(() async {
                      if (!await openSystemBrowser(
                        Uri.parse('https://www.last.fm/api/account'),
                      )) {
                        throw StateError('Navegador indisponível');
                      }
                    }),
              child: const UiText('Consultar minhas chaves'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: apiKey,
          obscureText: true,
          decoration: InputDecoration(
            labelText: ui(context, 'API key Last.fm'),
            helperText: ui(
              context,
              'Deixe vazio para manter a chave salva',
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: secret,
          obscureText: true,
          decoration: InputDecoration(
            labelText: ui(context, 'API secret Last.fm'),
            helperText: ui(context, 'Salvo no cofre do sistema'),
          ),
        ),
      ],
    ),
  ];

  List<Widget> lastfmCards() => [SettingsCard(child: lastfmContent())];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.providers,
    builder: (context, _) => widget.sourceOnly
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.providers.error != null)
                UiText(
                  widget.providers.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              microsoftContent(),
            ],
          )
        : ListView(
            shrinkWrap: widget.shrinkWrap,
            physics: widget.shrinkWrap
                ? const NeverScrollableScrollPhysics()
                : null,
            padding: EdgeInsets.zero,
            children: [
              SizedBox(
                height: widget.providers.busy ? 4 : 0,
                child: widget.providers.busy
                    ? const LinearProgressIndicator()
                    : null,
              ),
              if (widget.providers.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 24),
                  child: UiText(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (widget.onlyMicrosoft)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: UiText(
                          'Active sources',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      KeyedSubtree(
                        key: const ValueKey('sources.add'),
                        child: PopupMenuButton<String>(
                          tooltip: ui(context, 'Adicionar fonte'),
                          enabled: !widget.providers.anyMicrosoftBusy,
                          onSelected: (value) async {
                            if (value == 'local') {
                              widget.onAddFolder?.call();
                            } else if (value == 'files') {
                              widget.onAddFiles?.call();
                            } else if (additionalSourceTypes.containsKey(
                              value,
                            )) {
                              await addAdditionalSource(
                                context,
                                widget.providers.additional,
                                value,
                                widget.onImported,
                              );
                            } else {
                              if (!widget.providers.microsoftConnected &&
                                  widget.providers.microsoftSources.length ==
                                      1) {
                                setState(() => addingMicrosoft = true);
                              } else {
                                await widget.providers.run(() async {
                                  await widget.providers
                                      .createMicrosoftSource();
                                });
                              }
                            }
                          },
                          // 4.0 design: each source with an icon and a
                          // line saying what it connects to.
                          itemBuilder: (context) {
                            PopupMenuItem<String> option(
                              String value,
                              IconData icon,
                              String title,
                              String note,
                            ) => PopupMenuItem(
                              value: value,
                              height: 64,
                              child: Row(
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: SizedBox.square(
                                      dimension: 38,
                                      child: Center(
                                        child: MtIcon(icon, size: 18),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        UiText(
                                          title,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        UiText(
                                          note,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                            const notes = {
                              'google': 'Somente leitura, com subpastas',
                              'webdav': 'Endereço da pasta de música no servidor',
                              'jellyfin': 'Seu servidor de mídia',
                              'emby': 'Seu servidor de mídia',
                              'smb': 'Compartilhamento de rede do Windows',
                            };
                            return [
                              if (widget.onAddFolder != null)
                                option(
                                  'local',
                                  Icons.folder,
                                  'Pasta deste computador',
                                  'Arquivos neste computador',
                                ),
                              if (widget.onAddFiles != null)
                                option(
                                  'files',
                                  Icons.music_note,
                                  'Arquivos deste computador',
                                  'Escolha faixas soltas',
                                ),
                              option(
                                'onedrive',
                                Icons.cloud,
                                'OneDrive pessoal',
                                'Conecte com o seu Client ID',
                              ),
                              for (final type in additionalSourceTypes.entries)
                                option(
                                  type.key,
                                  type.key == 'jellyfin' || type.key == 'emby'
                                      ? Icons.dns
                                      : type.key == 'smb'
                                      ? Icons.folder_shared
                                      : Icons.cloud,
                                  type.value,
                                  notes[type.key] ?? '',
                                ),
                            ];
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                MtIcon(Icons.add),
                                SizedBox(width: 8),
                                UiText('Adicionar fonte'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (widget.onlyMicrosoft && widget.localSources != null)
                SettingsCard(child: widget.localSources!),
              if (widget.onlyMicrosoft) ...[
                AdditionalSourceSettings(
                  sources: widget.providers.additional,
                  onChanged: widget.onImported,
                ),
                for (final source in widget.providers.microsoftSources)
                  if (source.microsoftConnected ||
                      source.microsoftFolderSelected ||
                      source.sourceId != 'legacy')
                    SettingsCard(
                      padding: 0,
                      child: ExpansionTile(
                        key: ValueKey(source.sourceId),
                        leading: const MtIcon(Icons.cloud),
                        title: Text(source.microsoftSourceLabel),
                        subtitle: Text(
                          '${ui(context, source.microsoftConnected ? "Conectado" : "Reconectar conta")} · ${uiSourceFolder(context, source.selectedFolderLabel)}',
                        ),
                        initiallyExpanded: false,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: ProviderSettingsPage(
                              providers: source,
                              onImported: widget.onImported,
                              onlyMicrosoft: true,
                              sourceOnly: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 24),
                if (!widget.providers.microsoftConnected && addingMicrosoft)
                  SettingsCard(child: microsoftContent()),
              ] else ...[
                BrainzSettings(providers: widget.providers, policyOnly: true),
                ...lastfmCards(),
                BrainzSettings(
                  providers: widget.providers,
                  onImported: widget.onImported,
                ),
              ],
            ],
          ),
  );
}
