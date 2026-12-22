import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../library/community_data.dart';
import '../library/lastfm_profile.dart';
import '../persistence/scrobble_archive.dart';
import '../sources/provider_connections.dart';
import 'playlist_import_review.dart';
import '../sources/microsoft_auth.dart' show openSystemBrowser;
import 'settings_card.dart';
import 'settings_controls.dart';
import 'ui_language.dart';

class BrainzSettings extends StatefulWidget {
  const BrainzSettings({
    super.key,
    required this.providers,
    this.policyOnly = false,
    this.onImported,
  });
  final ProviderConnections providers;
  final bool policyOnly;
  final VoidCallback? onImported;
  @override
  State<BrainzSettings> createState() => _BrainzSettingsState();
}

class _BrainzSettingsState extends State<BrainzSettings> {
  final token = TextEditingController();
  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  Widget toggle(
    String key,
    String title,
    String subtitle, {
    bool fallback = false,
  }) {
    final p = widget.providers;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: UiText(title),
      subtitle: UiText(subtitle),
      value: p.preferences.getBool(key) ?? fallback,
      onChanged: p.busy
          ? null
          : (value) => p.run(() async {
              await p.preferences.setBool(key, value);
              if (key == 'listenbrainz.scrobbling' && value) {
                await p.listenBrainz.flush();
              }
            }),
    );
  }

  /// Which service answers first. Shown only when there is a choice to make.
  List<Widget> priority() {
    final p = widget.providers;
    if (p.listenBrainz.user.isEmpty ||
        !p.lastfmConnected && p.profileIndex.user.isEmpty) {
      return [];
    }
    final saved = p.profileIndex.updatedAt?.toLocal().toIso8601String();
    final date = saved == null ? '' : ' · ${saved.substring(0, 10)}';
    return [
      SettingRow(
        label: 'Priorizar dados de',
        controlWidth: 260,
        control: MtSelect<DataSource>(
          key: const ValueKey('integrations.priority'),
          value: p.dataPriority,
          translate: false,
          items: {
            DataSource.listenbrainz: 'ListenBrainz',
            DataSource.lastfm: p.lastfmPro
                ? 'Last.fm'
                : 'Last.fm · ${ui(context, 'só dados salvos')}$date',
          },
          onChanged: p.busy
              ? null
              : (value) => p.run(() async {
                  await p.preferences.setString(
                    dataSourcePriorityKey,
                    value.name,
                  );
                }),
        ),
      ),
      const SizedBox(height: 8),
      const UiText(
        'Vale para rankings, mixes, semelhantes, card do álbum e a fonte inicial das Estatísticas. Se faltar um dado, o outro serviço é usado. Os envios não mudam.',
      ),
      const SizedBox(height: 16),
    ];
  }

  /// Adds the loved tracks found in the library to the local favorites, after
  /// the user reviews uncertain matches and confirms.
  Future<void> importFavorites() async {
    final p = widget.providers;
    await p.run(() async {
      final remote = await p.listenBrainzFavorites.loved();
      final tracks = await p.store.loadTracks(
        includeCovers: false,
        includeHidden: true,
      );
      final report = await compute(matchLastFmProfile, (remote, tracks));
      if (!mounted) return;
      if (report.entries.isEmpty) {
        throw StateError('Nenhum favorito retornado pelo ListenBrainz');
      }
      if (report.unresolved > 0) {
        final accepted = await showDialog<List<String>>(
          context: context,
          builder: (_) => PlaylistImportReview(report: report, tracks: tracks),
        );
        if (accepted == null || !mounted) return;
      }
      if (report.ids.isEmpty) return;
      final count = report.ids.toSet().length;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const UiText('Importar favoritos do ListenBrainz?'),
          content: Text(
            uiFormat(
              context,
              '$count faixas serão adicionadas aos favoritos locais. Seus favoritos existentes serão preservados.',
              '$count tracks will be added to your local favorites. Existing favorites are preserved.',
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
      await p.store.setFavorites(report.ids, true);
      widget.onImported?.call();
    });
  }

  Widget card(String title, List<Widget> children) => SettingsCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiText(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.providers,
    builder: (context, _) {
      final p = widget.providers, lb = p.listenBrainz;
      if (widget.policyOnly) {
        return card('Dados e recomendações', [
          const UiText(
            'As integrações são opcionais. A biblioteca, favoritos, histórico e seleção local de faixas continuam funcionando sem contas externas.',
          ),
          const SizedBox(height: 16),
          ...priority(),
          toggle(
            'integrations.local_only',
            'Usar apenas dados locais',
            'Impede novas consultas de metadados, rankings e similaridades. Dados já salvos continuam disponíveis. Os envios de reproduções e favoritos são controlados separadamente abaixo.',
          ),
          toggle(
            'lastfm.recommendations',
            'Consultar dados do Last.fm',
            'Permite consultas de similaridades, rankings e perfil. Não altera a chave existente nem as opções de envio.',
            fallback: true,
          ),
          toggle(
            'listenbrainz.recommendations',
            'Consultar recomendações do ListenBrainz',
            'Rankings, artistas semelhantes, álbuns, tags e seus mais ouvidos. Envia nomes de artistas ao MusicBrainz e ao ListenBrainz. Requer a conta conectada.',
          ),
          const UiText(
            'A seleção local usa gêneros e afinidade nas playlists; época e favoritos ajudam a ordenar. Sem informação suficiente, os modos de reprodução usam suas alternativas locais. Não há análise do áudio.',
          ),
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card('ListenBrainz', [
            const UiText(
              'Registre suas reproduções em uma conta independente do Last.fm. Conectar não ativa os envios. O histórico anterior não é exportado automaticamente.',
            ),
            const SizedBox(height: 12),
            UiText(
              lb.status,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            SettingRow(
              label: 'Token ListenBrainz',
              description: 'Salvo somente no cofre seguro do sistema',
              controlWidth: 280,
              control: TextField(
                controller: token,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: ui(context, 'Token ListenBrainz'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton(
                  onPressed: p.busy
                      ? null
                      : () => p.run(() async {
                          await lb.connect(token.text);
                          token.clear();
                          await p.listenBrainzFavorites.reconnected();
                        }),
                  child: const UiText('Validar e conectar'),
                ),
                TextButton(
                  onPressed: p.busy || lb.user.isEmpty
                      ? null
                      : () => p.run(lb.disconnect),
                  child: const UiText('Desconectar'),
                ),
                TextButton(
                  onPressed: () => openSystemBrowser(
                    Uri.parse('https://listenbrainz.org/settings/'),
                  ),
                  child: const UiText('Obter meu token'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            toggle(
              'listenbrainz.now_playing',
              'Enviar música atual',
              'Mostra a faixa que está tocando no ListenBrainz.',
            ),
            toggle(
              'listenbrainz.scrobbling',
              'Enviar reproduções ao ListenBrainz',
              'Registra faixas após metade da duração ou quatro minutos ouvidos. Pendências ficam vinculadas à conta que as criou; pausar o envio preserva a fila.',
            ),
            toggle(
              'listenbrainz.sync_favorites',
              'Enviar novos favoritos ao ListenBrainz',
              'Ao favoritar uma faixa no app, marcar também no ListenBrainz. Desfavoritar no app não remove o favorito no serviço.',
            ),
            if (p.listenBrainzFavorites.status.isNotEmpty) ...[
              UiText(p.listenBrainzFavorites.status),
              const SizedBox(height: 12),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const ValueKey('listenbrainz.import_favorites'),
                onPressed: p.busy || lb.user.isEmpty ? null : importFavorites,
                child: const UiText('Importar favoritos do ListenBrainz'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('listenbrainz.read_again'),
                onPressed: p.busy
                    ? null
                    : () => p.run(
                        () => ScrobbleArchive(
                          p.store.database,
                        ).clear('listenbrainz'),
                      ),
                child: const UiText('Esquecer reproduções lidas'),
              ),
            ),
            const UiText(
              'Use só se você editou ou apagou reproduções antigas no site: a próxima atualização das Estatísticas lê tudo de novo.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton(
                  onPressed: p.busy ? null : () => p.run(lb.flush),
                  child: const UiText('Processar pendentes'),
                ),
                TextButton(
                  onPressed: () async {
                    final rows = await lb.outbox();
                    if (!context.mounted) return;
                    final counts = <String, int>{};
                    for (final row in rows) {
                      final s = row['status'] as String;
                      counts[s] = (counts[s] ?? 0) + 1;
                    }
                    const labels = {
                      'pending': 'Aguardando envio',
                      'sent': 'Enviados',
                      'auth_required': 'Reconexão necessária',
                      'ambiguous': 'Resposta incerta (sem reenvio automático)',
                      'rejected': 'Recusados',
                      'sending': 'Enviando',
                    };
                    await showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const UiText('Envios ListenBrainz'),
                        content: Text(
                          rows.isEmpty
                              ? ui(context, 'Nenhum envio nesta conta.')
                              : '${ui(context, 'Últimos 100 registros:')}\n${counts.entries.map((e) => '${ui(context, labels[e.key] ?? e.key)}: ${e.value}').join('\n')}',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const UiText('Fechar'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const UiText('Consultar fila'),
                ),
              ],
            ),
          ]),
          card('MusicBrainz', [
            const UiText(
              'Complemento de metadados, sem scrobbling e sem necessidade de conectar uma conta. Não substitui o ListenBrainz.',
            ),
            toggle(
              'musicbrainz.enabled',
              'Complementar gêneros de artistas',
              'Quando a biblioteca não encontra similares, consulta a identificação e os gêneros do artista para procurar opções locais. Não modifica seus arquivos. Consultas são limitadas e os resultados ficam em cache.',
            ),
            const UiText(
              'Artistas com nomes ambíguos não são associados automaticamente. A opção “Usar apenas dados locais” bloqueia novas consultas.',
            ),
          ]),
        ],
      );
    },
  );
}
