import 'dart:async';

import 'vivid.dart' show thousands;
import 'vivid_dialog.dart';
import 'package:flutter/material.dart';

import '../library/community_data.dart';
import '../library/listenbrainz_favorite_sync.dart';
import '../library/lastfm_profile.dart';
import '../library/play_history.dart';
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
    return SettingSwitch(
      key: ValueKey(key),
      label: title,
      description: subtitle,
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
        'Vale para rankings, mixes, semelhantes e card do álbum. Se faltar um dado, o outro serviço é usado. Os envios não mudam.',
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
      final report = await matchProfileAway(remote, tracks);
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
        builder: (context) => MtDialog(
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
        return card('Recomendações e histórico', [
          SettingSwitch(
            key: const ValueKey('integrations.unified_history'),
            label: 'Juntar o que tocou em outros players',
            description:
                'O que outros players registraram no ListenBrainz ou no Last.fm entra no histórico, nas contagens e no Descobrir. O que tocou aqui e também foi enviado conta uma vez.',
            value: p.unifiedHistory,
            onChanged: p.busy ? null : p.setUnifiedHistory,
          ),
          if (p.unifiedHistory && p.playHistory != null)
            _TogetherStatus(p.playHistory!),
          const Divider(height: 1),
          toggle(
            'listenbrainz.recommendations',
            'Consultar recomendações do ListenBrainz',
            'Rankings, artistas semelhantes, álbuns, tags e seus mais ouvidos. Envia nomes de artistas ao MusicBrainz e ao ListenBrainz. Requer a conta conectada.',
          ),
          const Divider(height: 1),
          toggle(
            'lastfm.recommendations',
            'Consultar dados do Last.fm',
            'Permite buscar artistas parecidos, rankings e dados do seu perfil. Não muda a chave nem os envios.',
            fallback: true,
          ),
          ...priority(),
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card('ListenBrainz', [
            const UiText(
              'Registra o que você ouve em uma conta separada do Last.fm. Depois de conectar, ative os envios. O histórico antigo não é enviado.',
            ),
            const SizedBox(height: 6),
            if (lb.user.isNotEmpty)
              SettingRow(
                label: 'Conta',
                description: lb.status,
                control: OutlinedButton(
                  onPressed: p.busy ? null : () => p.run(lb.disconnect),
                  child: const UiText('Desconectar'),
                ),
              )
            else ...[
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
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    onPressed: p.busy
                        ? null
                        : () => p.run(() async {
                            await lb.connect(token.text);
                            token.clear();
                            await p.listenBrainzFavorites.reconnected();
                            unawaited(p.playHistory?.update());
                          }),
                    child: const UiText('Validar e conectar'),
                  ),
                  TextButton(
                    onPressed: () => openSystemBrowser(
                      Uri.parse('https://listenbrainz.org/settings/'),
                    ),
                    child: const UiText('Obter meu token'),
                  ),
                  UiText(
                    lb.status,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            const Divider(height: 1),
            toggle(
              'listenbrainz.now_playing',
              'Mostrar o que está tocando',
              'Mostra a faixa que está tocando no ListenBrainz.',
            ),
            toggle(
              'listenbrainz.scrobbling',
              'Enviar reproduções ao ListenBrainz',
              'Conta uma reprodução depois da metade da faixa ou de quatro minutos. Se você pausar o envio, a fila fica guardada.',
            ),
            _FavoriteTwins(providers: p, onReview: importFavorites),
            if (p.listenBrainzFavorites.status.isNotEmpty)
              UiText(p.listenBrainzFavorites.status),
            const Divider(height: 1),
            ExpansionTile(
              key: const ValueKey('listenbrainz.more'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: 4, bottom: 8),
              title: const UiText(
                'Envios, favoritos e reproduções lidas',
                style: settingLabel,
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton(
                  onPressed: p.busy ? null : () => p.run(lb.flush),
                  child: const UiText('Enviar pendentes'),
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
                      'ambiguous': 'Sem confirmação (não reenviado)',
                      'rejected': 'Recusados',
                      'sending': 'Enviando',
                    };
                    await showDialog<void>(
                      context: context,
                      builder: (context) => MtDialog(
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
                  child: const UiText('Ver fila'),
                ),
                OutlinedButton(
                  key: const ValueKey('listenbrainz.import_favorites'),
                  onPressed: p.busy || lb.user.isEmpty ? null : importFavorites,
                  child: const UiText('Importar favoritos do ListenBrainz'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SettingRow(
              label: 'Esquecer reproduções lidas',
              description:
                  'Apaga a cópia deste computador e lê a conta desde o início. As contagens caem e voltam aos poucos.',
              control: TextButton(
                key: const ValueKey('listenbrainz.read_again'),
                onPressed: p.busy
                    ? null
                    : () => p.run(() async {
                        await ScrobbleArchive(
                          p.store.database,
                        ).clear('listenbrainz');
                        unawaited(p.playHistory?.restart());
                      }),
                child: const UiText('Esquecer'),
              ),
            ),
              ],
            ),
          ]),
        ],
      );
    },
  );
}

/// Many favorites would leave at once: the person decides.
Future<void> askFavoritesLeaving(
  BuildContext context,
  ListenBrainzFavoriteSync twins,
) async {
  final plan = twins.waiting;
  if (plan == null) return;
  final here = thousands(context, plan.leaveHere.length),
      there = thousands(context, plan.leaveThere.length);
  final answer = await showDialog<String>(
    context: context,
    builder: (context) => MtDialog(
      title: const UiText('Tirar tantos favoritos?'),
      content: SizedBox(
        width: 460,
        child: Text(
          uiFormat(
            context,
            [
              if (plan.leaveHere.isNotEmpty)
                '$here favoritos saíram do ListenBrainz e sairiam também do app.',
              if (plan.leaveThere.isNotEmpty)
                '$there favoritos saíram do app e sairiam também do ListenBrainz.',
              'Manter todos devolve os favoritos ao lado em que faltam.',
            ].join('\n\n'),
            [
              if (plan.leaveHere.isNotEmpty)
                '$here favorites left ListenBrainz and would leave the app too.',
              if (plan.leaveThere.isNotEmpty)
                '$there favorites left the app and would leave ListenBrainz too.',
              'Keep all gives the favorites back to the side that misses them.',
            ].join('\n\n'),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('favorites.leaving.later'),
          onPressed: () => Navigator.pop(context, 'later'),
          child: const UiText('Decidir depois'),
        ),
        OutlinedButton(
          key: const ValueKey('favorites.leaving.keep'),
          onPressed: () => Navigator.pop(context, 'keep'),
          child: const UiText('Manter todos'),
        ),
        FilledButton(
          key: const ValueKey('favorites.leaving.remove'),
          onPressed: () => Navigator.pop(context, 'remove'),
          child: const UiText('Tirar'),
        ),
      ],
    ),
  );
  switch (answer) {
    case 'keep':
      await twins.apply(plan, keepAll: true);
    case 'remove':
      await twins.apply(plan);
    default:
      await twins.later();
  }
}

/// The favorites of the app and of ListenBrainz, kept the same.
class _FavoriteTwins extends StatefulWidget {
  const _FavoriteTwins({required this.providers, required this.onReview});
  final ProviderConnections providers;
  final Future<void> Function() onReview;
  @override
  State<_FavoriteTwins> createState() => _FavoriteTwinsState();
}

class _FavoriteTwinsState extends State<_FavoriteTwins> {
  ListenBrainzFavoriteSync get twins => widget.providers.favoriteTwins;
  bool busy = false;
  String error = '';

  Future<void> work(Future<void> Function() job) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await job();
    } catch (_) {
      error =
          'Não foi possível comparar os favoritos. O app tenta de novo mais tarde.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// The first time joins both sides, after showing what goes and comes.
  Future<void> join() => work(() async {
    final plan = await twins.compare();
    if (plan == null || !mounted) return;
    String n(int value) => thousands(context, value);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => MtDialog(
        title: const UiText('Juntar os favoritos?'),
        content: SizedBox(
          width: 460,
          child: Text(
            uiFormat(
              context,
              [
                '${n(plan.arrive.length)} entram no app.',
                '${n(plan.send.length)} são enviados ao ListenBrainz, aos poucos.',
                if (plan.doubts > 0)
                  '${n(plan.doubts)} ficam em dúvida, para você rever.',
                if (plan.outside > 0)
                  '${n(plan.outside)} não estão na sua biblioteca e ficam só no ListenBrainz.',
                '\nNada sai de nenhum dos lados agora. Depois, desfavoritar vale nos dois.',
              ].join('\n'),
              [
                '${n(plan.arrive.length)} enter the app.',
                '${n(plan.send.length)} are sent to ListenBrainz, little by little.',
                if (plan.doubts > 0)
                  '${n(plan.doubts)} are uncertain, for you to review.',
                if (plan.outside > 0)
                  '${n(plan.outside)} are not in your library and stay only on ListenBrainz.',
                '\nNothing leaves either side now. Later, removing a favorite applies to both.',
              ].join('\n'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('favorites.join'),
            onPressed: () => Navigator.pop(context, true),
            child: const UiText('Juntar'),
          ),
        ],
      ),
    );
    if (yes == true) await twins.apply(plan);
  });

  Future<void> compareNow() => work(() async {
    if (twins.waiting == null) await twins.run();
    if (mounted && twins.waiting != null) {
      await askFavoritesLeaving(context, twins);
    }
  });

  @override
  Widget build(BuildContext context) {
    final p = widget.providers;
    final connected = p.listenBrainz.user.isNotEmpty;
    final on = twins.on && twins.joined;
    final sending = p.preferences.getBool('listenbrainz.sync_favorites') ?? false;
    final waits = busy || twins.working;
    final last = twins.last?.toLocal();
    String two(int n) => '$n'.padLeft(2, '0');
    final muted = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingSwitch(
          key: const ValueKey('listenbrainz.favorites_both'),
          label: 'Sincronizar favoritos com o ListenBrainz',
          description: sending && !on
              ? 'Hoje só os favoritos novos são enviados. Com a chave ligada, os dois lados ficam iguais: uma vez por dia, quando nada está tocando.'
              : 'Uma vez por dia, quando nada está tocando. Favoritar ou desfavoritar vale nos dois lados.',
          value: on,
          onChanged: waits || !connected
              ? null
              : (value) => value ? join() : work(twins.turnOff),
        ),
        if (waits)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: UiText('Lendo os favoritos do ListenBrainz…', style: muted),
          )
        else if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: UiText(error, style: muted),
          ),
        if (on)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton(
                  key: const ValueKey('listenbrainz.favorites_now'),
                  onPressed: waits ? null : compareNow,
                  child: const UiText('Sincronizar agora'),
                ),
                if (twins.doubts > 0)
                  TextButton(
                    onPressed: waits ? null : widget.onReview,
                    child: Text(
                      '${ui(context, 'Rever as músicas em dúvida')} (${twins.doubts})',
                    ),
                  ),
                if (last != null)
                  Text(
                    uiFormat(
                      context,
                      'Última vez em ${two(last.day)}/${two(last.month)}, ${two(last.hour)}:${two(last.minute)}',
                      'Last time on ${last.year}-${two(last.month)}-${two(last.day)}, ${two(last.hour)}:${two(last.minute)}',
                    ),
                    style: muted,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// How much came from other players and how the reading goes.
class _TogetherStatus extends StatelessWidget {
  const _TogetherStatus(this.history);
  final PlayHistory history;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: history,
    builder: (context, _) {
      final plays = thousands(context, history.plays);
      final missing = thousands(context, history.missing);
      final since = history.since?.year;
      final year = history.year;
      final muted = TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      final lines = [
        history.plays == 0
            ? uiFormat(
                context,
                'Nada veio de outros players ainda.',
                'Nothing came from other players yet.',
              )
            : uiFormat(
                context,
                '$plays reproduções de outros players desde $since · $missing de músicas fora da biblioteca',
                '$plays plays from other players since $since · $missing of songs outside the library',
              ),
        if (history.working)
          year == null
              ? uiFormat(context, 'Atualizando…', 'Updating…')
              : uiFormat(context, 'Lendo $year…', 'Reading $year…')
        else if (history.failed)
          uiFormat(
            context,
            'A leitura parou e continua na próxima atualização.',
            'The reading stopped and goes on in the next update.',
          ),
      ];
      return Padding(
        key: const ValueKey('integrations.unified_status'),
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final line in lines) Text(line, style: muted)],
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton(
                    key: const ValueKey('integrations.read_all'),
                    onPressed: history.working ? null : history.readAgain,
                    child: const UiText('Ler tudo de novo'),
                  ),
                  OutlinedButton(
                    onPressed: history.working ? null : history.update,
                    child: const UiText('Atualizar agora'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
