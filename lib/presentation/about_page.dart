import 'dart:async';
import 'vivid_dialog.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../application/app_update.dart';
import '../application/update_check.dart';
import 'update_notice.dart';

import 'package:url_launcher/url_launcher.dart';

import 'backup_panel.dart' show backupDate;
import 'settings_card.dart';
import 'settings_controls.dart';
import 'support_card.dart';
import 'design_icon.dart';
import 'ui_language.dart';
import 'whats_new.dart';

const musicTimeRepository = 'https://github.com/eugilvando/Music-Time-Player';
const musicTimeSite = 'https://eugilvando.github.io/Music-Time-Player/';

/// The survey, one form for each language; it asks for no account.
const surveyPortuguese =
    'https://docs.google.com/forms/d/e/1FAIpQLSd_Hw9t-DejeYh9pkFfuQ6WzTxRululQZpFEiCJCav1aIs3lw/viewform';
const surveyEnglish =
    'https://docs.google.com/forms/d/e/1FAIpQLSfw_GwrYVvjSmIwbAF1hwxA0XjNwCEoGV7wB2qFbwk3Zt6heg/viewform';

class MusicTimeAbout extends StatefulWidget {
  const MusicTimeAbout({
    super.key,
    this.support,
    this.updates,
    this.update,
    this.onInstall,
    this.report,
  });

  /// The checks of the app. Without it, only the ones asked here.
  final UpdateWatch? updates;

  /// Downloads and installs a new version. Without it, only the page of the
  /// version opens.
  final AppUpdate? update;
  final Future<void> Function()? onInstall;

  /// The text for a report, given the installed version.
  final Future<String> Function(String version)? report;

  /// Address of the support page. Without it, the one of the language; empty:
  /// no card.
  final String? support;
  @override
  State<MusicTimeAbout> createState() => _MusicTimeAboutState();
}

class _MusicTimeAboutState extends State<MusicTimeAbout> {
  PackageInfo? info;
  late final UpdateWatch updates = widget.updates ??
      UpdateWatch(
        null,
        platform: Platform.operatingSystem,
        version: () async => (await PackageInfo.fromPlatform()).version,
      );
  String get installedVersion => info == null
      ? ui(context, 'Versão indisponível')
      : '${info!.version}${info!.buildNumber.isEmpty ? '' : '+${info!.buildNumber}'}';

  @override
  void initState() {
    super.initState();
    loadVersion();
  }

  @override
  void dispose() {
    if (widget.updates == null) updates.dispose();
    super.dispose();
  }

  Future<void> loadVersion() async {
    try {
      final value = await PackageInfo.fromPlatform();
      if (mounted) setState(() => info = value);
    } catch (_) {
      // Do not display a guessed or hardcoded version.
    }
  }

  String? answer() => switch (updates.answer) {
    UpdateAnswer.none => ui(context, 'Nenhuma versão compatível encontrada.'),
    UpdateAnswer.latest => ui(
      context,
      'Você já usa a versão mais recente disponível para este sistema.',
    ),
    UpdateAnswer.failed => ui(
      context,
      'Não foi possível verificar. Confira sua conexão e tente novamente.',
    ),
    _ => updates.found == null
        ? null
        : uiFormat(
            context,
            'Nova versão disponível: ${updates.found!.version}',
            'New version available: ${updates.found!.version}',
          ),
  };

  Future<void> copyReport() async {
    var done = false;
    try {
      final text = await widget.report!(info == null ? '?' : installedVersion);
      await Clipboard.setData(ClipboardData(text: text));
      done = true;
    } catch (_) {
      // Said below.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      done
          ? Notice(content: const UiText('Informações copiadas.'))
          : Notice.error(
              content: const UiText('Não foi possível copiar as informações.'),
            ),
    );
  }

  Future<void> open(BuildContext context, String path) =>
      openPage(context, '$musicTimeRepository$path');

  Future<void> openPage(BuildContext context, String address) async {
    try {
      if (await launchUrl(
        Uri.parse(address),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      /* Keep the page usable when no external browser is available. */
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        Notice.error(content: UiText('Não foi possível abrir o navegador.')),
      );
    }
  }

  Widget version() {
    final said = answer();
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            'Versão e atualizações',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          SelectableText(installedVersion, key: const ValueKey('about.version')),
          if (updates.last case final last?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                uiFormat(
                  context,
                  'Verificada em ${backupDate(context, last)}',
                  'Checked on ${backupDate(context, last)}',
                ),
                style: TextStyle(
                  fontSize: 13.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (updates.found != null && widget.update == null)
                FilledButton(
                  key: const ValueKey('about.download'),
                  onPressed: () =>
                      openPage(context, updates.found!.page.toString()),
                  child: const UiText('Abrir download e notas'),
                ),
              OutlinedButton(
                key: const ValueKey('about.check'),
                onPressed: updates.checking ? null : updates.check,
                child: UiText(
                  updates.checking ? 'Verificando…' : 'Verificar atualização',
                ),
              ),
              OutlinedButton(
                key: const ValueKey('about.news'),
                onPressed: () => showNews(
                  context,
                  onNotes: () => openPage(context, allNotes),
                ),
                child: const UiText('Novidades da versão'),
              ),
              OutlinedButton(
                key: const ValueKey('about.notes'),
                onPressed: () => openPage(context, allNotes),
                child: const UiText('Notas de todas as versões'),
              ),
            ],
          ),
          if (said != null)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(said)),
          if (widget.update case final update?
              when updates.found != null || update.step != UpdateStep.none) ...[
            const SizedBox(height: 16),
            UpdatePanel(
              key: const ValueKey('about.update'),
              update: update,
              floating: false,
              onInstall: () => unawaited(widget.onInstall?.call()),
              onPage: (page) => unawaited(openPage(context, '$page')),
            ),
          ],
          if (widget.updates != null) ...[
            const SizedBox(height: 22),
            const UiText(
              'Verificar sozinho',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            PillChoice<String>(
              key: const ValueKey('about.period'),
              value: updates.period,
              items: const {
                'open': 'Ao abrir o app',
                'day': 'Todo dia',
                'week': 'Toda semana',
                'month': 'Todo mês',
                'never': 'Nunca',
              },
              onChanged: updates.setPeriod,
            ),
            const SizedBox(height: 10),
            const UiText(
              'Ao abrir o app, a verificação espera cerca de 1 minuto para não pesar a abertura.',
            ),
          ],
          const SizedBox(height: 14),
          if (widget.update case final update?) ...[
            SettingSwitch(
              key: const ValueKey('about.download_alone'),
              label: 'Baixar sozinho',
              description:
                  'Deixa a versão nova pronta. Instalar continua sendo escolha sua.',
              value: update.downloadsAlone,
              onChanged: update.setDownloadsAlone,
            ),
            const SizedBox(height: 8),
            const UiText(
              'Consulta as releases públicas no GitHub e confere o arquivo antes de instalar.',
            ),
          ] else
            const UiText(
              'Consulta as releases públicas no GitHub. O download e a instalação são manuais.',
            ),
        ],
      ),
    );
  }

  Widget opinion() => SettingsCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UiText('Sua opinião', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const ValueKey('about.survey'),
              icon: const MtIcon(Icons.open_in_new, size: 18),
              onPressed: () => openPage(
                context,
                uiFormat(context, surveyPortuguese, surveyEnglish),
              ),
              label: const UiText('Responder à pesquisa'),
            ),
            if (widget.report != null)
              OutlinedButton.icon(
                key: const ValueKey('about.report'),
                icon: const MtIcon(Icons.content_copy, size: 18),
                onPressed: copyReport,
                label: const UiText('Copiar informações para o relato'),
              ),
            OutlinedButton.icon(
              key: const ValueKey('about.issues'),
              icon: const MtIcon(Icons.open_in_new, size: 18),
              onPressed: () => open(context, '/issues'),
              label: const UiText('Escrever no GitHub'),
            ),
          ],
        ),
        if (widget.report != null) ...[
          const SizedBox(height: 14),
          const UiText(
            'As informações têm versão, sistema, tamanho da biblioteca e tipos de fonte. Sem nomes de músicas nem contas.',
          ),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Image.asset('assets/branding/icon.png', width: 72, height: 72),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Music Time',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w700, fontSize: 40),
                      ),
                      const SizedBox(height: 8),
                      const UiText('Sua música, do seu jeito.'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const UiText(
              'Player para músicas do computador, da rede e de servidores de mídia.',
            ),
            const SizedBox(height: 16),
            const UiText('Design e desenvolvimento: Gilvando Souza'),
            const SizedBox(height: 8),
            const UiText(
              'Projeto pessoal desenvolvido com design engineering e assistência de IA.',
            ),
          ],
        ),
      ),
      ListenableBuilder(
        listenable: Listenable.merge([updates, widget.update]),
        builder: (context, _) => version(),
      ),
      opinion(),
      SettingsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'GitHub',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const SelectableText(musicTimeRepository),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('about.site'),
                  icon: const MtIcon(Icons.open_in_new, size: 18),
                  onPressed: () => openPage(
                    context,
                    uiFormat(context, musicTimeSite, '${musicTimeSite}en/'),
                  ),
                  label: const UiText('Site do Music Time'),
                ),
                OutlinedButton.icon(
                  icon: const MtIcon(Icons.open_in_new, size: 18),
                  onPressed: () => open(context, ''),
                  label: const UiText('Código no GitHub'),
                ),
                OutlinedButton.icon(
                  icon: const MtIcon(Icons.open_in_new, size: 18),
                  onPressed: () => openPage(context, allNotes),
                  label: const UiText('Versões e notas'),
                ),
              ],
            ),
          ],
        ),
      ),
      SupportCard(link: widget.support),
      SettingsCard(
        child: ExpansionTile(
          title: const UiText('Licenças, privacidade e informações técnicas'),
          children: [
            const UiText(
              'Licença MIT · componentes de terceiros possuem suas próprias licenças.',
            ),
            const SizedBox(height: 12),
            const UiText(
              'Construído com Flutter, Dart, MediaKit/libmpv e SQLite.',
            ),
            const SizedBox(height: 12),
            const SelectableText(
              'Solar Icons © 480 Design · CC BY 4.0\nhttps://solar-icons.dev/ · https://creativecommons.org/licenses/by/4.0/\nPhosphor Icons © Phosphor Icons · MIT\nhttps://phosphoricons.com/',
            ),
            const SizedBox(height: 12),
            const UiText(
              'Dados e biblioteca ficam no seu dispositivo. Conexões opcionais consultam os serviços configurados; backups não são enviados ao GitHub.',
            ),
            const SizedBox(height: 12),
            const UiText(
              'OneDrive e Google Drive são opcionais e só funcionam com o seu próprio ID de aplicativo. Para usar, ligue Nuvem com ID próprio em Fontes e biblioteca. A disponibilidade depende das regras de cada provedor.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'Music Time',
                    applicationVersion: installedVersion,
                  ),
                  child: const UiText('Licenças de terceiros'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      open(context, '/blob/main/THIRD_PARTY_NOTICES.md'),
                  child: const UiText('Avisos legais'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      open(context, '/blob/main/docs/provider-setup.md'),
                  child: const UiText('Configurar provedores'),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}
