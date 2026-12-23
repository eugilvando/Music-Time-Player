import 'vivid_dialog.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../application/update_check.dart';

import 'package:url_launcher/url_launcher.dart';

import 'settings_card.dart';
import 'support_card.dart';
import 'design_icon.dart';
import 'ui_language.dart';

const musicTimeRepository = 'https://github.com/eugilvando/Music-Time-Player';
const musicTimeSite = 'https://eugilvando.github.io/Music-Time-Player/';

class MusicTimeAbout extends StatefulWidget {
  const MusicTimeAbout({super.key, this.support = supportLink});

  /// Address of the donation page. Empty: no card.
  final String support;
  @override
  State<MusicTimeAbout> createState() => _MusicTimeAboutState();
}

class _MusicTimeAboutState extends State<MusicTimeAbout> {
  PackageInfo? info;
  bool checking = false;
  String? result;
  AppRelease? update;
  String get installedVersion => info == null
      ? ui(context, 'Versão indisponível')
      : '${info!.version}${info!.buildNumber.isEmpty ? '' : '+${info!.buildNumber}'}';

  @override
  void initState() {
    super.initState();
    loadVersion();
  }

  Future<void> loadVersion() async {
    try {
      final value = await PackageInfo.fromPlatform();
      if (mounted) setState(() => info = value);
    } catch (_) {
      // Do not display a guessed or hardcoded version.
    }
  }

  Future<void> check() async {
    if (checking) return;
    setState(() {
      checking = true;
      result = null;
      update = null;
    });
    try {
      final installed = info ?? await PackageInfo.fromPlatform();
      final release = await checkForUpdate(Platform.operatingSystem);
      if (!mounted) return;
      setState(() {
        info = installed;
        if (release == null) {
          result = 'Nenhuma versão compatível encontrada.';
        } else if (compareVersions(release.version, installed.version) > 0) {
          update = release;
          result = uiFormat(
            context,
            'Nova versão disponível: ${release.version}',
            'New version available: ${release.version}',
          );
        } else {
          result =
              'Você já usa a versão mais recente disponível para este sistema.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => result = 'Não foi possível verificar. Confira sua conexão e tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => checking = false);
    }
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
      SettingsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              'Versão e atualizações',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            SelectableText(installedVersion, key: ValueKey('about.version')),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: checking ? null : check,
                  child: UiText(
                    checking ? 'Verificando…' : 'Verificar atualização',
                  ),
                ),
                if (update != null)
                  FilledButton(
                    onPressed: () => open(
                      context,
                      update!.page.toString().substring(
                        musicTimeRepository.length,
                      ),
                    ),
                    child: const UiText('Abrir download e notas'),
                  ),
              ],
            ),
            if (result != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: UiText(result!),
              ),
            const SizedBox(height: 8),
            const UiText(
              'Consulta as releases públicas no GitHub. O download e a instalação são manuais.',
            ),
          ],
        ),
      ),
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
                  onPressed: () => open(context, '/releases'),
                  label: const UiText('Versões e notas'),
                ),
                OutlinedButton.icon(
                  icon: const MtIcon(Icons.open_in_new, size: 18),
                  onPressed: () => open(context, '/issues'),
                  label: const UiText('Relatar um problema'),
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
