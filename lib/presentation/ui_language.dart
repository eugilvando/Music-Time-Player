import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class UiLanguage {
  const UiLanguage(this.code);
  final String code;
}

class UiLanguageDelegate extends LocalizationsDelegate<UiLanguage> {
  const UiLanguageDelegate();
  @override
  bool isSupported(Locale locale) => {'pt', 'en'}.contains(locale.languageCode);
  @override
  Future<UiLanguage> load(Locale locale) =>
      SynchronousFuture(UiLanguage(locale.languageCode));
  @override
  bool shouldReload(UiLanguageDelegate old) => false;
}

/// Only interface labels use this catalog. Music metadata is displayed verbatim.
String ui(BuildContext context, String value) =>
    switch (Localizations.of<UiLanguage>(context, UiLanguage)?.code) {
      'en' => englishLabel(value),
      'pt' => portugueseLabel(value),
      _ => value,
    };

/// Messages that carry numbers or names, translated in both directions.
/// Each `{}` is a variable part and keeps its order in both languages.
const messageTemplates = <(String, String)>[
  (
    'Serviço indisponível (HTTP {}).',
    'Service unavailable (HTTP {}).',
  ),
  (
    'Last.fm: erro {}',
    'Last.fm: error {}',
  ),
  (
    'Last.fm indisponível (erro {}). Tente novamente mais tarde.',
    'Last.fm is unavailable (error {}). Try again later.',
  ),
  (
    'Last.fm rejeitou o envio (código {}).',
    'Last.fm rejected the submission (code {}).',
  ),
  (
    'Conectado como {}. Ative os envios abaixo.',
    'Connected as {}. Enable submissions below.',
  ),
  (
    'Último envio: {}',
    'Last submission: {}',
  ),
  (
    'ListenBrainz recusou um envio ({}).',
    'ListenBrainz rejected a submission ({}).',
  ),
  (
    'ListenBrainz recusou um favorito ({}).',
    'ListenBrainz rejected a favorite ({}).',
  ),
  (
    'O serviço Brainz está indisponível (HTTP {}). Tente novamente mais tarde.',
    'The Brainz service is unavailable (HTTP {}). Try again later.',
  ),
  (
    'O conteúdo musical não pôde ser lido (HTTP {}). Tente novamente para renovar o endereço temporário.',
    'The music content could not be read (HTTP {}). Retry to renew the temporary address.',
  ),
  (
    'Arquivo musical: leitura inicial confirmada ({} bytes, sem salvar o áudio).',
    'Music file: initial read confirmed ({} bytes, audio not saved).',
  ),
  (
    'Linha {}: referência ambígua entre contas/fontes. {} referência(s) precisam de revisão. Localize a faixa ou remova-a da importação.',
    'Line {}: ambiguous reference between accounts or sources. {} reference(s) need review. Locate the track or remove it from the import.',
  ),
  (
    'Linha {}: faixa não encontrada no catálogo sincronizado. {} referência(s) precisam de revisão. Localize a faixa ou remova-a da importação.',
    'Line {}: track not found in the synchronized catalog. {} reference(s) need review. Locate the track or remove it from the import.',
  ),
];
final _templatePatterns = <String, RegExp>{};
String? _fromTemplate(String value, {required bool toEnglish}) {
  for (final (portuguese, english) in messageTemplates) {
    final source = toEnglish ? portuguese : english;
    final pattern = _templatePatterns[source] ??= RegExp(
      '^${source.split('{}').map(RegExp.escape).join(r'([\s\S]+?)')}\$',
    );
    final match = pattern.firstMatch(value);
    if (match == null) continue;
    var group = 0;
    return (toEnglish ? english : portuguese).replaceAllMapped(
      '{}',
      (_) => match[++group]!,
    );
  }
  return null;
}

final _portugueseLabels = <String, String>{
  for (final pair in englishLabels.entries) pair.value: pair.key,
  'Artist mix': 'Mix de artista',
};
final _portugueseCaseLabels = {
  for (final pair in _portugueseLabels.entries)
    pair.key.toLowerCase(): pair.value,
};
String portugueseLabel(String value) {
  final exact =
      _portugueseLabels[value] ?? _portugueseCaseLabels[value.toLowerCase()];
  if (exact != null) return exact;
  final indexed = RegExp(r'^(\d+) tracks indexed$').firstMatch(value);
  if (indexed != null) return '${indexed[1]} faixas indexadas';
  final updated = RegExp(r'^(\d+) tracks · Updated (.+)$').firstMatch(value);
  if (updated != null) return '${updated[1]} faixas · Atualizado ${updated[2]}';
  final failed = RegExp(r'^The source request failed \(HTTP (\d+)\)\.$')
      .firstMatch(value);
  if (failed != null) {
    return 'A solicitação da fonte falhou (HTTP ${failed[1]}).';
  }
  return _fromTemplate(value, toEnglish: false) ?? value;
}

String uiSourceFolder(BuildContext context, String value) =>
    const {
      'Nenhuma pasta selecionada',
      'Raiz do OneDrive (todas as pastas)',
      'Raiz do OneDrive',
      'Toda a conta',
    }.contains(value)
    ? ui(context, value)
    : value;

/// The same with English first, for the statistics.
String insightText(BuildContext context, String en, String pt) =>
    Localizations.of<UiLanguage>(context, UiLanguage)?.code == 'pt' ? pt : en;

String uiFormat(BuildContext context, String portuguese, String english) =>
    Localizations.of<UiLanguage>(context, UiLanguage)?.code == 'en'
    ? english
    : portuguese;

/// Number with the decimal mark of the language: "3,6" / "3.6". Whole
/// numbers have no decimals.
String uiDecimal(BuildContext context, double value, {int digits = 1}) {
  var text = value.toStringAsFixed(digits);
  if (digits > 0 && double.parse(text) == double.parse(text).roundToDouble()) {
    text = double.parse(text).round().toString();
  }
  return Localizations.of<UiLanguage>(context, UiLanguage)?.code == 'en'
      ? text
      : text.replaceAll('.', ',');
}

/// "1 faixa" / "2 faixas": the noun follows the count in both languages.
String uiCount(
  BuildContext context,
  Object? count,
  String singular,
  String plural,
) => '$count ${ui(context, '$count' == '1' ? singular : plural)}';

String englishLabel(String value) {
  final exact = englishLabels[value];
  if (exact != null) return exact;
  final searchProgress = RegExp(
    r'^Atualizando busca: (\d+) faixas processadas…$',
  ).firstMatch(value);
  if (searchProgress != null) {
    return 'Updating search: ${searchProgress[1]} tracks processed…';
  }
  final migration = RegExp(
    r'^Atualizando o catálogo da versão (\d+) para (\d+)…$',
  ).firstMatch(value);
  if (migration != null) {
    return 'Updating catalog from version ${migration[1]} to ${migration[2]}…';
  }
  if (value.startsWith('Atualizando Last.fm: ')) {
    return 'Updating Last.fm: ${englishLabel(value.substring('Atualizando Last.fm: '.length))}';
  }
  for (final pair in const {
    'Mix · ': 'Genre mix · ',
    'Quantidade de itens: ': 'Item count: ',
    'Faixas: ': 'Tracks: ',
    'Selecionada: ': 'Selected: ',
    'Navegando: ': 'Browsing: ',
    'Repetir: ': 'Repeat: ',
    'Restaurando conexão Last.fm…': 'Restoring Last.fm connection…',
  }.entries) {
    if (value.startsWith(pair.key)) {
      return '${pair.value}${value.substring(pair.key.length)}';
    }
  }
  return _fromTemplate(value, toEnglish: true) ?? value;
}

class UiText extends StatelessWidget {
  const UiText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
    this.semanticsLabel,
    this.textScaler,
  });
  final TextScaler? textScaler;
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  final String? semanticsLabel;
  @override
  Widget build(BuildContext context) => Text(
    ui(context, data),
    style: style,
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel,
    textScaler: textScaler,
  );
}

const englishLabels = <String, String>{
  'Algumas faixas estão em uso e foram mantidas.':
      'Some tracks are in use and were kept.',
  'Remove todas as cópias permanentes listadas. As faixas continuam no catálogo e nas playlists; originais e cache automático são preservados. Faixas em uso são mantidas.':
      'Removes all the permanent copies listed. Tracks stay in the catalog and playlists; originals and automatic cache are preserved. Tracks in use are kept.',
  'Exibição da biblioteca': 'Library display',
  'Modo offline e disponibilidade': 'Offline mode and availability',
  'Manutenção da biblioteca': 'Library maintenance',
  'Voltar para Fontes': 'Back to Sources',
  'Abrir manutenção': 'Open maintenance',
  'Mostra só o que toca sem internet: músicas deste computador, downloads e cache. Nada é apagado.':
      'Shows only what plays without internet: music on this computer, downloads and cache. Nothing is deleted.',
  'Diagnóstico, correções e reparos. É de uso ocasional: abra só se algo estiver errado, como músicas que sumiram ou depois de converter arquivos.':
      'Diagnostics, fixes and repairs. Occasional use: open it only if something is wrong, such as missing songs or after converting files.',
  'Limpar faixas órfãs': 'Clean orphan tracks',
  'Não foi possível limpar. Pause a música e aguarde a sincronização terminar.':
      'Could not clean. Pause the music and wait for the sync to finish.',
  'Copiar lista': 'Copy list',
  'Pasta dos dados': 'Data folder',
  'Aqui ficam o banco de dados, as capas e os arquivos do app. Feche o Music Time antes de mexer nesses arquivos.':
      'The database, covers and app files are kept here. Close Music Time before touching these files.',
  'Abrir pasta': 'Open folder',
  'Copiar caminho': 'Copy path',
  'Caminho copiado.': 'Path copied.',
  'Não foi possível localizar a pasta dos dados.':
      'Could not find the data folder.',
  'Não foi possível abrir a pasta. Copie o caminho e abra no gerenciador de arquivos.':
      'Could not open the folder. Copy the path and open it in your file manager.',
  'Não mudam reproduções, favoritas nem playlists. Reconstruir a busca resolve resultados que não aparecem.':
      'These do not change plays, favorites or playlists. Rebuilding the search fixes results that do not show up.',
  'Arquivos de faixas antigas': 'Files of old tracks',
  'Cache e downloads de faixas que saíram da fonte ou foram vinculadas a outro arquivo, como os MP3 depois de converter para Opus.':
      'Cache and downloads of tracks that left the source or were linked to another file, such as the MP3 files after converting to Opus.',
  'Nada para limpar.': 'Nothing to clean.',
  'Procurar arquivos antigos': 'Search for old files',
  'Limpar arquivos antigos?': 'Clean old files?',
  'Remove o cache e os downloads de faixas que saíram da fonte ou foram vinculadas a outro arquivo. Reproduções, favoritas e playlists não mudam.':
      'Removes the cache and downloads of tracks that left the source or were linked to another file. Plays, favorites and playlists do not change.',
  'Não foi possível procurar arquivos antigos.':
      'Could not search for old files.',
  'Arquivos antigos removidos.': 'Old files removed.',
  'Não foi possível limpar. Pause a música e aguarde os downloads terminarem.':
      'Could not clean. Pause the music and wait for downloads to finish.',
  'Armazenamento': 'Storage',
  'Arquivos offline': 'Offline files',
  'Backup e restauração': 'Backup and restore',
  'Fontes e biblioteca': 'Sources and library',
  'Manutenção e diagnóstico': 'Maintenance and diagnostics',
  'Resumo e cache': 'Summary and cache',
  'Tema, cores, ícones, fontes e animações voltam ao padrão. O idioma, a biblioteca e as playlists são preservados.':
      'Theme, colors, icons, fonts and animations return to the defaults. Language, library and playlists are preserved.',
  'Estabilidade do áudio': 'Audio stability',
  'Reduzir cortes no áudio': 'Reduce audio dropouts',
  'Usa buffers maiores e reconecta quando a rede falha. Vale na próxima abertura do app.':
      'Uses larger buffers and reconnects when the network fails. Applies the next time the app opens.',
  'Abrir as configurações': 'Open settings',
  'Atalhos globais': 'Global shortcuts',
  'Funcionam mesmo com outro programa em primeiro plano.':
      'They work even while another program is in front.',
  'Em uso por outro programa.': 'Used by another program.',
  'Definir': 'Set',
  'Mostrar o Music Time': 'Show Music Time',
  'Pressione a nova combinação com Ctrl ou Alt. Esc cancela.':
      'Press the new combination with Ctrl or Alt. Esc cancels.',
  'Remover atalho': 'Remove shortcut',
  'Mini player': 'Mini player',
  'Voltar à janela completa': 'Back to the full window',
  'Nada tocando': 'Nothing playing',
  'Ative a sincronização automática, programe o timer para dormir e confira a saúde da biblioteca.':
      'Turn on automatic sync, set the sleep timer and check your library health.',
  'Depois, em Configurações': 'Later, in Settings',
  'Ajuste a aparência': 'Adjust the appearance',
  'Escolha pastas deste computador ou conecte uma nuvem. Os arquivos originais não são alterados.':
      'Choose folders on this computer or connect a cloud. Your original files are not changed.',
  'Adicione sua música': 'Add your music',
  'Atualiza pastas locais e fontes conectadas com o app aberto. Só começa quando nada está tocando.':
      'Updates local folders and connected sources while the app is open. It only starts when nothing is playing.',
  'Uma vez por dia': 'Once a day',
  'Uma vez por semana': 'Once a week',
  'A cada 15 dias': 'Every 15 days',
  'Uma vez por mês': 'Once a month',
  'A cada 2 meses': 'Every 2 months',
  'A cada 3 meses': 'Every 3 months',
  'A cada 6 meses': 'Every 6 months',
  'Uma vez por ano': 'Once a year',
  'Sincronizar favoritos com o ListenBrainz': 'Keep favorites the same on ListenBrainz',
  'Uma vez por dia, quando nada está tocando. Favoritar ou desfavoritar vale nos dois lados.':
      'Once a day, when nothing is playing. Adding or removing a favorite applies to both sides.',
  'Hoje só os favoritos novos são enviados. Com a chave ligada, os dois lados ficam iguais: uma vez por dia, quando nada está tocando.':
      'Today only new favorites are sent. With this on, both sides stay the same: once a day, when nothing is playing.',
  'Lendo os favoritos do ListenBrainz…': 'Reading the ListenBrainz favorites…',
  'Favoritos atualizados no ListenBrainz.': 'Favorites updated on ListenBrainz.',
  'Juntar os favoritos?': 'Join the favorites?',
  'Decidir depois': 'Decide later',
  'Manter todos': 'Keep all',
  'Tirar tantos favoritos?': 'Remove this many favorites?',
  'Rever as músicas em dúvida': 'Review the uncertain songs',
  'Não foi possível comparar os favoritos. O app tenta de novo mais tarde.':
      'The favorites could not be compared. The app tries again later.',
  'A cada 6 horas': 'Every 6 hours',
  'A cada hora': 'Every hour',
  'Desligada': 'Off',
  'Intervalo': 'Interval',
  'Sincronização': 'Sync',
  'Sincronização automática': 'Automatic sync',
  'Limite de faixas (opcional)': 'Track limit (optional)',
  'Ordem': 'Order',
  'Adicionar regra': 'Add rule',
  'Qualquer regra (OU)': 'Any rule (OR)',
  'Todas as regras (E)': 'All rules (AND)',
  'Regras da playlist': 'Playlist rules',
  'Remover regra': 'Remove rule',
  'Valor': 'Value',
  'Nova playlist inteligente': 'New smart playlist',
  'Nenhuma playlist inteligente criada.': 'No smart playlist yet.',
  'Seleções por regras, recalculadas a partir da biblioteca.':
      'Rule-based selections, recalculated from your library.',
  'Playlists inteligentes': 'Smart playlists',
  'Editar regras': 'Edit rules',
  'Não foi possível salvar a playlist.': 'Could not save the playlist.',
  'Playlist salva.': 'Playlist saved.',
  'Excluir playlist inteligente?': 'Delete smart playlist?',
  'Não foi possível calcular as playlists.':
      'Could not calculate the playlists.',
  'Aleatória': 'Random',
  'Mais tocadas': 'Most played',
  'Adicionadas recentemente': 'Recently added',
  'Artista e álbum': 'Artist and album',
  'fora dos últimos (dias)': 'not in the last (days)',
  'nos últimos (dias)': 'in the last (days)',
  'fora dos últimos': 'not in the last',
  'nos últimos': 'in the last',
  'Última vez': 'Last time',
  'não': 'no',
  'sim': 'yes',
  'menor que': 'less than',
  'maior que': 'greater than',
  'é diferente de': 'is not',
  'é igual a': 'is',
  'não contém': 'does not contain',
  'contém': 'contains',
  'Tocada': 'Played',
  'Adicionada': 'Added',
  'Favorita': 'Favorite',
  'Esquecer reproduções lidas': 'Forget listens already read',
  'Apaga a cópia deste computador e lê a conta desde o início. As contagens caem e voltam aos poucos.':
      'Deletes the copy on this computer and reads the account from the beginning. The counts drop and come back little by little.',
  'Ler tudo de novo': 'Read everything again',
  'Desfoque na barra flutuante': 'Blur behind the floating bar',
  'Desfoca o que passa por baixo da barra. Desligue se a rolagem engasgar; a barra fica mais opaca.':
      'Blurs what scrolls under the bar. Turn it off if scrolling stutters; the bar becomes more opaque.',
  'Ouvidas': 'Heard',
  'Nunca ouvidas': 'Never heard',
  'Visíveis': 'Visible',
  'Visíveis e ocultos': 'Visible and hidden',
  'Só ocultos': 'Hidden only',
  'Limpar tudo': 'Clear all',
  'Mostrar só': 'Show only',
  'Conteúdo': 'Content',
  'Escuta': 'Listening',
  'Nenhum resultado': 'No results',
  'Digite para ver mais resultados.': 'Type to see more results.',
  'Espaço usado': 'Space used',
  'Década': 'Decade',
  'Número de álbuns': 'Number of albums',
  'Número de faixas': 'Number of tracks',
  'Origem da cor de destaque': 'Accent color source',
  'Cor do Windows': 'Windows color',
  'Capa do álbum': 'Album cover',
  'Manual': 'Manual',
  'Cor reserva': 'Fallback color',
  'Usa a cor escolhida abaixo.': 'Uses the color chosen below.',
  'Acompanha a capa do álbum que está tocando. Em capas sem cor, vale a cor escolhida abaixo.':
      'Follows the cover of the album playing. For covers without color, the color chosen below is used.',
  'Adicionar esta pasta': 'Add this folder',
  'Adicionar pasta': 'Add folder',
  'Remover pasta': 'Remove folder',
  'Atraso após iniciar': 'Delay after startup',
  'Conectado': 'Connected',
  'Desconectado': 'Disconnected',
  'Aguardando autorização': 'Waiting for authorization',
  'Rádio de gênero': 'Genre radio',
  'Rádio da década': 'Decade radio',
  'Rádio da faixa': 'Track radio',
  'Rádio do álbum': 'Album radio',
  'Rádio dos favoritos': 'Favorites radio',
  'Rádio de descoberta': 'Discovery radio',
  'Tipo': 'Type',
  'Status': 'Status',
  'Arquivos selecionados': 'Selected files',
  'Pasta local': 'Local folder',
  'Última sincronização': 'Last sync',
  'Ausentes': 'Missing',
  'Somente online': 'Online only',
  'Sincronizar agora': 'Sync now',
  'Cancelando…': 'Canceling…',
  'Preparando…': 'Preparing…',
  'Sincronizar todas as fontes': 'Sync all sources',
  'Ainda não sincronizadas de uma vez.': 'Not synced all at once yet.',
  'Pronto: biblioteca atualizada.': 'Done: library updated.',
  'Tudo em dia: nada novo nas fontes.': 'Up to date: nothing new in the sources.',
  'Nada novo nas outras fontes.': 'Nothing new in the other sources.',
  'Sincronização cancelada. O que já entrou continua na biblioteca.': 'Sync canceled. What was already added stays in the library.',
  'Nenhuma fonte conectada para sincronizar.': 'No connected source to sync.',
  'Playlist criada': 'Playlist created',
  'Não foi possível criar a playlist.': 'Could not create the playlist.',
  'de música': 'of music',
  'Artistas e álbuns': 'Artists and albums',
  'Favoritas': 'Favorites',
  'faixas marcadas': 'marked tracks',
  'Adicionadas no último mês': 'Added in the last month',
  'novidades na coleção': 'new in your collection',
  'esperando a primeira vez': 'waiting for their first play',
  'Já ouvidas': 'Already played',
  'da biblioteca': 'of the library',
  'Sua biblioteca em números': 'Your library in numbers',
  'Vale para a barra do topo, a seta da Biblioteca e o menu lateral. Desligar aqui tira só do menu: as abas e os cards da Biblioteca têm ordem própria, em Biblioteca, Organizar biblioteca. Um grupo vira um botão com menu na barra de cima e um título no menu lateral.':
      'It applies to the top bar, the Library arrow and the side menu. Turning a page off here takes it only out of the menu: the tabs and the cards of the Library have their own order, in Library, Organize library. A group becomes one button with a menu in the top bar and a heading in the sidebar.',
  'Novo grupo': 'New group',
  'Renomear grupo': 'Rename group',
  'Nome do grupo': 'Group name',
  'Desfazer grupo': 'Ungroup',
  'Grupo': 'Group',
  'Fora de grupos': 'Outside groups',
  'Novo grupo…': 'New group…',
  'Artistas semelhantes': 'Similar artists',
  'Semelhante': 'Similar',
  'Sua escuta': 'Your listening',
  'Do seu perfil': 'From your profile',
  'Do seu histórico': 'From your history',
  'Dados da comunidade': 'Community data',
  'Suas reproduções': 'Your plays',
  'Ouvintes': 'Listeners',
  'Sair da tela cheia': 'Exit full screen',
  'Timer para dormir': 'Sleep timer',
  'Tocando agora / tela cheia': 'Now playing / full screen',
  'Tela cheia': 'Full screen',
  'A remoção não terminou. Pause a reprodução e tente novamente.':
      'Removal did not finish. Pause playback and try again.',
  'Diminuir': 'Decrease',
  'Aumentar': 'Increase',
  'Atual: Material Symbols. Também Solar e Phosphor.':
      'Current: Material Symbols. Also Solar and Phosphor.',
  'Estilo': 'Style',
  'Tamanho dos ícones': 'Icon size',
  'Prévia': 'Preview',
  'Biblioteca, Favoritos, Reproduzir, Aleatório, Configurações.':
      'Library, Favorites, Play, Shuffle, Settings.',
  'Suave reduz a música atual enquanto a próxima entra.':
      'Smooth lowers the current song while the next one enters.',
  'Sobrepõe as músicas sem alterar o volume.':
      'Overlaps the songs without changing the volume.',
  'Ajusta o ponto da transição quando possível.':
      'Adjusts the transition point when possible.',
  'Como funciona: a análise de início e final está disponível para arquivos WAV locais compatíveis. O automático usa a duração das músicas quando não pode analisá-las. Mix only é ignorado quando a sobreposição não pode ser validada.':
      'How it works: start and end analysis is available for compatible local WAV files. Automatic uses song length when it cannot analyze them. Mix only is ignored when the overlap cannot be validated.',
  'Escuro, Claro ou acompanhar o Sistema.':
      'Dark, Light or follow the System.',
  'Do Last.fm ou ListenBrainz': 'From Last.fm or ListenBrainz',
  'Scrobbles': 'Scrobbles',
  'Arquivos neste computador': 'Files on this computer',
  'Escolha faixas soltas': 'Pick single tracks',
  'Conecte com o seu Client ID': 'Connect with your own Client ID',
  'Endereço da pasta de música no servidor':
      'Music folder URL on your server',
  'Seu servidor de mídia': 'Your media server',
  'Compartilhamento de rede do Windows': 'Windows network share',
  'Google Drive': 'Google Drive',
  'WebDAV': 'WebDAV',
  'Jellyfin': 'Jellyfin',
  'Emby': 'Emby',
  'SMB': 'SMB',
  'Mostrar letras': 'Show lyrics',
  'POSIÇÃO': 'POSITION',
  'Centro': 'Center',
  'Acima': 'Above',
  'Suas favoritas': 'Your favorites',
  'Esquecidas': 'Forgotten',
  'Nunca tocadas': 'Never played',
  'Playlists automáticas': 'Automatic playlists',
  'ESTILO DA TELA DE REPRODUÇÃO': 'PLAYBACK SCREEN STYLE',
  'CAPA': 'COVER',
  'Só a capa': 'Only cover',
  'Só letras': 'Lyrics only',
  'Personalizar': 'Customize',
  'Ver histórico': 'See history',
  'Tamanho da barra': 'Bar size',
  'Pequena': 'Small',
  'Média': 'Medium',
  'Suas seleções e descobertas': 'Your selections and discoveries',
  'Escolhas rápidas': 'Quick picks',
  'Buscas recentes': 'Recent searches',
  'Mixes': 'Mixes',
  'Rádios': 'Radios',
  'Inteligentes': 'Smart',
  'Last.fm': 'Last.fm',
  'Reproduzir tudo': 'Play all',
  'reprodução': 'play',
  'dia': 'day',
  'dias': 'days',
  'Esta semana em números': 'This week in numbers',
  'Abrir estatísticas': 'Open statistics',
  'Músicas na biblioteca': 'Tracks in library',
  'na sua coleção': 'in your collection',
  'Ouvido esta semana': 'Played this week',
  'vs semana passada': 'vs last week',
  'Artista do ano': 'Top artist this year',
  'Sequência': 'Streak',
  'dias seguidos ouvindo': 'days in a row',
  'Mostrar só músicas offline na Início':
      'Show only offline music on Home',
  'A Início passa a listar apenas faixas já disponíveis offline.':
      'Home lists only tracks already available offline.',
  'Ir para': 'Jump to',
  'Sua escuta recente': 'Your recent listening',
  'Duração em minutos': 'Duration in minutes',
  'Fim da faixa': 'End of track',
  'Desligado': 'Off',
  'Pausa a reprodução depois de um tempo ou ao terminar a faixa.':
      'Pauses playback after a while or when the track ends.',
  'Tentar sincronizar novamente': 'Try syncing again',
  'Ouvir rádio': 'Hear radio',
  'Ouvir mix': 'Hear mix',
  'Ver menos': 'Show less',
  'Ver todos': 'Show all',
  'Minha': 'Mine',
  'Essencial': 'Essential',
  'Completa': 'Complete',
  'Mostrar esta lista': 'Show this list',
  'Limpar a busca ou sair da tela cheia':
      'Clear the search or leave full screen',
  'Buscar': 'Search',
  'Diminuir o volume': 'Lower the volume',
  'Índigo': 'Indigo',
  'Dar um tchan': 'Make it pop',
  'Uma cor para cada card. Desligado, o app usa só tons da cor de destaque.':
      'One color for each card. When off, the app uses only shades of the accent.',
  'Configuração inicial': 'Initial setup',
  'Refazer configuração inicial': 'Redo initial setup',
  'Escolha de novo idioma, tema, cores, letras e navegação. Sua biblioteca não muda.':
      'Choose language, theme, colors, text and navigation again. Your library does not change.',
  'Abas': 'Tabs',
  'Ações da pasta':
      'Folder actions',
  'Mostrar na biblioteca':
      'Show in the library',
  'Nenhuma pasta oculta.':
      'No hidden folder.',
  'Para ocultar uma pasta, clique nela com o botão direito e escolha Ocultar da biblioteca.':
      'To hide a folder, right-click it and choose Hide from library.',
  'Esta pasta está oculta: as músicas dela não aparecem na biblioteca, na busca nem nos mixes.':
      'This folder is hidden: its songs do not appear in the library, in the search or in the mixes.',
  'Todas':
      'All',
  'Este computador': 'This computer',
  'Buscar uma pasta': 'Find a folder',
  'Nesta pasta': 'In this folder',
  'Nenhuma pasta com esse nome.': 'No folder with this name.',
  'As pastas aparecem aqui quando houver músicas.':
      'The folders appear here when there is music.',
  'Não foi possível montar as pastas.': 'The folders could not be prepared.',
  'Volume de 10% a 90%':
      'Volume from 10% to 90%',
  'Volume em 100%': 'Volume at 100%',
  'Silenciar ou voltar o som':
      'Mute or bring the sound back',
  '1 a 9': '1 to 9',
  'Aumentar o volume': 'Raise the volume',
  'Reproduzir ou pausar': 'Play or pause',
  'Espaço': 'Space',
  'Atalhos de teclado': 'Keyboard shortcuts',
  'Fontes, Tocando agora, menu e barra do player voltam ao padrão. A biblioteca e as playlists são preservadas.':
      'Fonts, Now Playing, menu and player bar return to their defaults. Your library and playlists are preserved.',
  'Cores, fontes, menu, barra do player e demais ajustes visuais voltam ao padrão. A biblioteca e o idioma são preservados.':
      'Colors, fonts, menu, player bar and other visual adjustments return to their defaults. Your library and language are preserved.',
  'Crossfade': 'Crossfade',
  'Restaurar': 'Restore',
  'Capa': 'Cover',
  'Quando faltam artistas parecidos na biblioteca, busca os gêneros do artista no MusicBrainz para achar outros. Seus arquivos não mudam.':
      'When your library has no similar artists, looks up the artist\'s genres on MusicBrainz to find others. Your files are not changed.',
  'Permite buscar artistas parecidos, rankings e dados do seu perfil. Não muda a chave nem os envios.':
      'Allows looking up similar artists, charts and your profile data. The key and submissions are not changed.',
  'Conta uma reprodução depois da metade da faixa ou de quatro minutos. Se você pausar o envio, a fila fica guardada.':
      'Counts a play after half the track or four minutes. If you pause sending, the queue is kept.',
  'Imagens': 'Images',
  'músicas favoritas': 'favorite songs',
  'música favorita': 'favorite song',
  'artistas': 'artists',
  'gêneros': 'genres',
  'gênero': 'genre',
  'anos': 'years',
  'ano': 'year',

  'Recusados': 'Rejected',
  'Enviados': 'Sent',
  'Aguardando envio': 'Waiting to send',
  'Últimos 100 registros:': 'Last 100 records:',
  'Salvo somente no cofre seguro do sistema':
      'Saved only in the system secure vault',
  'Token ListenBrainz': 'ListenBrainz token',
  'scrobbles': 'scrobbles',
  'scrobble': 'scrobble',
  'filtro': 'filter',
  'arquivo': 'file',
  'álbuns': 'albums',
  'Equalizador indisponível': 'Equalizer unavailable',
  'Ganhos inválidos': 'Invalid gains',
  'Não foi possível alterar o volume.': 'Could not change the volume.',
  'Falha ao controlar reprodução.': 'Could not control playback.',
  'Falha ao avançar a faixa.': 'Could not skip the track.',
  'O ListenBrainz não reconheceu este token. Copie o User token em listenbrainz.org/settings. Se acabou de criar a conta ou trocar o token, aguarde e tente novamente.':
      'ListenBrainz did not recognize this token. Copy the User token at listenbrainz.org/settings. If you just created the account or changed the token, wait and try again.',
  'Método não permitido': 'Method not allowed',
  'Last.fm indisponível': 'Last.fm is unavailable',
  'Confira o usuário e período Last.fm':
      'Check the Last.fm user and period',
  'Informe a chave da API e o usuário Last.fm':
      'Enter the Last.fm API key and user',
  'Favoritos excedem 20 mil itens; importação não concluída':
      'Favorites exceed 20,000 items; import not completed',
  'Artista e título são obrigatórios': 'Artist and title are required',
  'ListenBrainz: selecione um período de até 365 dias. A leitura de todo o histórico exige a exportação do serviço.':
      'ListenBrainz: choose a period of up to 365 days. Reading the whole history requires the service export.',
  'vários artistas': 'various artists',
  'Pasta não informada': 'Folder not provided',
  'Década não informada': 'Decade not provided',
  'Índice inválido': 'Invalid index',
  'Dados do Last.fm indisponíveis. Confira usuário, chave e internet.':
      'Last.fm data unavailable. Check the username, key and internet.',
  'Não foi possível ler a conexão ListenBrainz.':
      'Could not read the ListenBrainz connection.',
  'Saia do modo offline para conectar o ListenBrainz.':
      'Leave offline mode to connect ListenBrainz.',
  'O token foi validado, mas não foi possível salvar a conexão no cofre do sistema. Tente novamente.':
      'The token was validated, but the connection could not be saved in the system vault. Try again.',
  'Desconectado. O que faltava enviar ficou salvo.':
      'Disconnected. What was left to send is saved.',
  'Não foi possível enviar ao ListenBrainz. Confira a conexão.':
      'Could not send to ListenBrainz. Check the connection.',
  'Envio adiado. As reproduções continuam salvas.':
      'Sending postponed. Your plays remain saved.',
  'O serviço não confirmou. O envio não foi repetido para não duplicar.':
      'The service did not confirm. It was not sent again to avoid duplicates.',
  'Fila ListenBrainz indisponível. Tente novamente.':
      'ListenBrainz queue unavailable. Try again.',
  'Sincronização em andamento': 'Sync in progress',
  'Pasta indisponível': 'Folder unavailable',
  'Sincronização cancelada. O que já foi lido ficou salvo; sincronize de novo para terminar.':
      'Sync canceled. What was already read is saved; sync again to finish.',
  'A leitura da fonte parou. Confira se a pasta está acessível e sincronize de novo.':
      'Reading the source stopped. Check that the folder is accessible and sync again.',
  'A playlist não contém faixas.': 'The playlist has no tracks.',
  'A operação não terminou. Confira o backup e o espaço em disco e tente de novo em Configurações → Sistema.':
      'The operation did not finish. Check the backup and disk space, then try again in Settings → System.',
  'Faixa em uso': 'Track in use',
  'Diretório gerenciado inválido': 'Invalid managed directory',
  'Arquivo fora do diretório gerenciado':
      'File outside the managed directory',
  'Arquivo gerenciado inválido': 'Invalid managed file',
  'Download indisponível': 'Download unavailable',
  'Faixa em reprodução': 'Track is playing',
  'Tabelas inválidas.': 'Invalid tables.',
  'Registro inválido.': 'Invalid record.',
  'Valor inválido.': 'Invalid value.',
  'Preferência inválida ou privada.': 'Invalid or private preference.',
  'Falha ao limpar preferências.': 'Could not clear preferences.',
  'Tipo de coluna inválido.': 'Invalid column type.',
  'Metadados inválidos.': 'Invalid metadata.',
  'Referências inválidas.': 'Invalid references.',
  'Solicitação inválida.': 'Invalid request.',
  'Solicitação incompatível.': 'Incompatible request.',
  'Ação inválida.': 'Invalid action.',
  'Preparando catálogo e preferências…':
      'Preparing catalog and preferences…',
  'Preparando proteção do backup…': 'Preparing backup protection…',
  'Uma imagem excede o limite do backup.':
      'An image exceeds the backup limit.',
  'Uma capa excede 32 MB. Exporte sem capas ou substitua essa imagem.':
      'A cover exceeds 32 MB. Export without covers or replace that image.',
  'Registro de backup inválido.': 'Invalid backup record.',
  'Catálogo de backup inválido.': 'Invalid backup catalog.',
  'Seções de backup inválidas.': 'Invalid backup sections.',
  'Backup incompleto ou com registros extras.':
      'Incomplete backup or extra records.',
  'Cabeçalho inválido.': 'Invalid header.',
  'Capa inválida.': 'Invalid cover.',
  'Referência de capa inválida.': 'Invalid cover reference.',
  'Perfil AutoEQ indisponível.': 'AutoEQ profile unavailable.',
  'Preset indisponível.': 'Preset unavailable.',
  'Bandeja indisponível': 'Tray unavailable',
  'Abrir Music Time': 'Open Music Time',
  'Reproduzir/Pausar': 'Play/Pause',
  'Sair': 'Exit',
  'Mostrar na pasta': 'Show in folder',
  'O arquivo não está mais nesse lugar.': 'The file is no longer there.',
  'Igualar o volume': 'Equal volume',
  'Passagem entre faixas': 'Passage between tracks',
  'Com o sistema': 'With the system',
  'Sem pausa': 'No pause',
  'Crossfade automático': 'Automatic crossfade',
  'Crossfade manual': 'Manual crossfade',
  'Por faixa': 'By track',
  'Por álbum': 'By album',
  'Deixa as músicas na mesma altura. Os arquivos não mudam.':
      'Brings the songs to the same loudness. The files do not change.',
  'Todas as músicas tocam na mesma altura. Bom para mixes e rádios.':
      'Every song plays at the same loudness. Good for mixes and radios.',
  'Cada disco mantém a diferença entre as suas faixas.':
      'Each record keeps the difference between its tracks.',
  'Cada música toca na altura em que foi gravada.':
      'Each song plays as loud as it was recorded.',
  'O que acontece quando uma música termina e outra começa.':
      'What happens when one song ends and another starts.',
  'Uma faixa emenda na outra, como no disco.':
      'One track joins the next, as on the record.',
  'Desfazer': 'Undo',
  'Fila limpa.': 'Queue cleared.',
  'Filas anteriores': 'Previous queues',
  'Fila sem nome': 'Unnamed queue',
  'As músicas desta fila não estão mais na biblioteca.': 'The songs of this queue are no longer in the library.',
  'Nenhuma fila parada': 'No queue left behind',
  'As filas trocadas antes do fim ficam aqui.': 'Queues changed before their end stay here.',
  'não terminada': 'unfinished',
  'não terminadas': 'unfinished',
  'Filas anteriores removidas.': 'Previous queues removed.',
  'Fila removida.': 'Queue removed.',
  'Remover todas': 'Remove all',
  'Retomar': 'Resume',
  'Mesclar com a fila atual': 'Merge with the current queue',
  'Tocar do início': 'Play from the start',
  'Ver todas': 'See all',
  'Voltar para a fila': 'Back to the queue',
  'Continuar ouvindo': 'Continue listening',
  'Capa e letra': 'Cover and lyrics',
  'Atualizando artistas…': 'Updating artists…',
  'Bandeja indisponível; fechar a janela encerrará o aplicativo.':
      'Tray unavailable; closing the window will quit the application.',
  'Os controles de mídia do Linux não puderam ser ativados.':
      'Linux media controls could not be enabled.',
  'Os controles de mídia do Windows não puderam ser ativados.':
      'Windows media controls could not be enabled.',
  'Não foi possível atualizar os controles de mídia do Windows.':
      'Could not update the Windows media controls.',
  'As integrações são opcionais: tudo no app funciona sem contas externas.':
      'Integrations are optional: everything in the app works without external accounts.',
  'As sugestões da biblioteca usam gêneros, playlists, época e favoritos. O áudio não é analisado.':
      'Library suggestions use genres, playlists, era and favorites. The audio is not analyzed.',
  'Registra o que você ouve em uma conta separada do Last.fm. Depois de conectar, ative os envios. O histórico antigo não é enviado.':
      'Records what you play in an account separate from Last.fm. After connecting, turn on submissions. Older history is not sent.',
  'Validar e conectar': 'Validate and connect',
  'Obter meu token': 'Get my token',
  'Mostra a faixa que está tocando no ListenBrainz.':
      'Shows the playing track on ListenBrainz.',
  'Enviar reproduções ao ListenBrainz': 'Send plays to ListenBrainz',
  'Reconexão necessária': 'Reconnection required',
  'Sem confirmação (não reenviado)': 'Not confirmed (not sent again)',
  'Nenhum envio nesta conta.': 'No submissions for this account.',
  'Envios ListenBrainz': 'ListenBrainz submissions',
  'Ver fila': 'See queue',
  'Completa os gêneros dos artistas. Não precisa de conta e não envia o que você ouve.':
      'Fills in artist genres. It needs no account and does not send what you play.',
  'Complementar gêneros de artistas': 'Complete artist genres',
  'Artistas com nomes ambíguos não são associados automaticamente. A opção “Usar apenas dados locais” bloqueia novas consultas.':
      'Artists with ambiguous names are not matched automatically. The “Use only local data” option blocks new requests.',
  'Mais músicas': 'More songs',
  'Não foi possível concluir. Aguarde operações em andamento e tente novamente. Confira se o backup é válido e se há espaço no disco.':
      'Could not finish. Wait for running operations and try again. Check that the backup is valid and there is disk space.',
  'Não foi possível consultar os downloads.':
      'Could not read the downloads.',
  'Remove somente cache automático. Downloads explícitos, músicas originais e a faixa em reprodução são preservados.':
      'Removes automatic cache only. Explicit downloads, original music and the playing track are preserved.',
  'Não foi possível limpar o cache.': 'Could not clear the cache.',
  'Remove somente esta cópia automática; original e downloads explícitos são preservados.':
      'Removes this automatic copy only; the original and explicit downloads are preserved.',
  'Não foi possível remover a cópia em cache.':
      'Could not remove the cached copy.',
  'Remove a seleção. Arquivos usados por outra seleção, cache automático e músicas originais são preservados.':
      'Removes the selection. Files used by another selection, automatic cache and original music are preserved.',
  'Preferência não salva': 'Preference not saved',
  'Não foi possível aplicar ou salvar o preset.':
      'Could not apply or save the preset.',
  'O arquivo de perfil é muito grande.': 'The profile file is too large.',
  'Informe um nome diferente para o perfil.':
      'Enter a different name for the profile.',
  'Já existe um preset com esse nome.':
      'A preset with this name already exists.',
  'Não foi possível salvar o preset.': 'Could not save the preset.',
  'Não foi possível remover o preset.': 'Could not remove the preset.',
  'O motor não conseguiu aplicar o equalizador.':
      'The engine could not apply the equalizer.',
  'Carregando início': 'Loading home',
  'Não foi possível carregar os dados. Tente novamente.':
      'Could not load the data. Try again.',
  'Contagem não informada': 'Count not provided',
  'Não foi possível restaurar o equalizador.':
      'Could not restore the equalizer.',
  'Não foi possível restaurar a biblioteca.':
      'Could not restore the library.',
  'Não foi possível salvar a fila.': 'Could not save the queue.',
  'Operação em andamento': 'Operation in progress',
  'Aguarde as operações em andamento.': 'Wait for running operations.',
  'Restaurando catálogo e capas…': 'Restoring catalog and covers…',
  'Áudio': 'Audio',
  'Não foi possível registrar histórico.': 'Could not record history.',
  'Resumo indisponível': 'Summary unavailable',
  'Edição': 'Edition',
  'Mesclar com outro álbum': 'Merge with another album',
  'Automático': 'Automatic',
  'Não foi possível carregar playlists.': 'Could not load playlists.',
  'Não foi possível salvar a alteração.': 'Could not save the change.',
  'Não foi possível ler a imagem.': 'Could not read the image.',
  'Last.fm — Últimas tocadas': 'Last.fm — Recently played',
  'Navegador indisponível': 'Browser unavailable',
  'Downloads de áudio': 'Audio downloads',
  'Capas no catálogo': 'Library covers',
  'As fotos serão buscadas novamente quando necessário. As músicas, capas do catálogo e downloads offline são preservados.':
      'Photos will be fetched again when needed. Music, catalog covers and offline downloads are preserved.',
  'Remove apenas arquivos temporários de downloads interrompidos. Downloads concluídos e músicas originais são preservados.':
      'Removes only temporary files from interrupted downloads. Completed downloads and original music are preserved.',
  'Tipo de preferência inválido': 'Invalid preference type',
  'Não foi possível salvar a configuração. Tente novamente.':
      'Could not save the setting. Try again.',
  'Não foi possível restaurar todas as preferências.':
      'Could not restore all preferences.',
  'Não salvo': 'Not saved',
  'Não foi possível salvar a aparência. Tente novamente.':
      'Could not save the appearance. Try again.',
  'Perfil de equalização inválido.': 'Invalid equalizer profile.',
  'O perfil contém mais de uma pré-amplificação.':
      'The profile has more than one preamp value.',
  'Use o arquivo ParametricEQ.txt exportado pelo AutoEQ. Filtros não reconhecidos não serão ignorados.':
      'Use the ParametricEQ.txt file exported by AutoEQ. Unknown filters are not ignored.',
  'Conexão cancelada.': 'Connection canceled.',
  'Resposta de autenticação inválida.':
      'Invalid authentication response.',
  'Não foi possível abrir a fila ListenBrainz.':
      'Could not open the ListenBrainz queue.',
  'Fonte não salva': 'Source not saved',
  'Use um nome de 1 a 80 caracteres.':
      'Use a name with 1 to 80 characters.',
  'Nome não salvo': 'Name not saved',
  'A pasta selecionada pertence a outra conta. Escolha a pasta musical desta conta antes de sincronizar.':
      'The selected folder belongs to another account. Choose this account\'s music folder before syncing.',
  'O OneDrive limitou as consultas. Aguarde um minuto e tente novamente.':
      'OneDrive is limiting requests. Wait a minute and try again.',
  'A conexão foi pausada pelo modo offline. Desative-o para conectar.':
      'The connection is paused by offline mode. Turn it off to connect.',
  'O ListenBrainz recusou a autenticação. Confira o User token em listenbrainz.org/settings.':
      'ListenBrainz rejected the authentication. Check the User token at listenbrainz.org/settings.',
  'O serviço Brainz negou o acesso (HTTP 403). Tente novamente mais tarde.':
      'The Brainz service denied access (HTTP 403). Try again later.',
  'O serviço Brainz limitou as consultas. Aguarde um minuto e tente novamente.':
      'The Brainz service is limiting requests. Wait a minute and try again.',
  'Outra conta está fazendo login.': 'Another account is signing in.',
  'Esta fonte pertence a outra conta. Reconecte a conta original ou use Adicionar fonte para uma nova conta.':
      'This source belongs to another account. Reconnect the original account or use Add source for a new one.',
  'Pasta selecionada: leitura autorizada.':
      'Selected folder: read access confirmed.',
  'Selecione uma pasta': 'Select a folder',
  'Resumo não salvo': 'Summary not saved',
  'Sincronização cancelada': 'Sync canceled',
  'Esta pasta pertence a outra conta. Abra o seletor novamente.':
      'This folder belongs to another account. Open the picker again.',
  'Inicie a autorização primeiro': 'Start the authorization first',
  'Não foi possível carregar a letra. Tentar novamente':
      'Could not load lyrics. Retry',
  'Nenhuma letra encontrada. Coloque um LRC/TXT ao lado do áudio ou inclua a letra nas tags. Tentar novamente':
      'No lyrics found. Add a matching LRC/TXT beside the audio file, or embed lyrics in its tags. Retry',
  'Letra': 'Lyrics',
  'Dados locais': 'Local data',
  'filtros': 'filters',
  'música': 'song',
  'Música': 'Song',
  'Faixa': 'Track',
  'álbum': 'album',
  'faixa da biblioteca': 'library track',
  'artista': 'artist',
  'playlist': 'playlist',
  'A pasta não retornou uma lista WebDAV.':
      'The server did not return a WebDAV listing.',
  'Use uma URL HTTPS sem credenciais nem parâmetros. HTTP exige permissão explícita.':
      'Use an HTTPS server URL without credentials or query parameters. HTTP requires explicit permission.',
  'Use um caminho UNC do Windows, como \\\\servidor\\pasta\\Músicas. Autentique pelo Gerenciador de Credenciais do Windows.':
      'Use a Windows UNC path such as \\\\server\\share\\Music. Authenticate through Windows Credential Manager.',
  'O servidor não retornou uma sessão de usuário válida.':
      'The server did not return a valid user session.',
  'Endereço da API do Google inválido.': 'Invalid Google API endpoint.',
  'O servidor retornou um endereço fora desta fonte.':
      'The server returned a URL outside this source.',
  'A resposta da fonte excede o limite de tamanho.':
      'The source response exceeds its size limit.',
  'A fonte está temporariamente indisponível. Tente mais tarde.':
      'The source is temporarily unavailable. Retry later.',
  'Reconecte a conta da fonte desta faixa.':
      'Reconnect the source account for this track.',
  'Abrir download e notas': 'Open download and release notes',
  'Não foi possível verificar. Confira sua conexão e tente novamente.':
      'Could not check for updates. Check your connection and try again.',
  'Você já usa a versão mais recente disponível para este sistema.':
      'You are using the latest release available for this system.',
  'Nenhuma versão compatível encontrada.': 'No compatible release found.',
  'Informações copiadas.': 'Information copied.',
  'A fonte desta música está fora do ar.':
      'The source of this song is not available right now.',
  'Indisponível agora': 'Not available now',
  'Fora do ar': 'Not available',
  'Verificar agora': 'Check now',
  'Ver fontes': 'See sources',
  'Desligar': 'Turn off',
  'Disponibilidade das fontes': 'Availability of the sources',
  'Modo offline automático': 'Automatic offline mode',
  'Liga sem conexão e desliga quando ela volta.':
      'Turns on without a connection and off when it returns.',
  'Avisar quando uma fonte sair do ar ou voltar':
      'Tell when a source stops answering or returns',
  'Downloads em espera': 'Downloads waiting',
  'Ver downloads': 'See downloads',
  'Não foi possível copiar as informações.':
      'The information could not be copied.',
  'Novidades da versão': "What's new",
  'Todas as notas': 'All notes',
  'Depois': 'Later',
  'Atualizar': 'Update',
  'Esconder': 'Hide',
  'Ver novidades': "See what's new",
  'Baixar sozinho': 'Download by itself',
  'Ao abrir o app': 'When the app opens',
  'Reiniciar e atualizar': 'Restart and update',
  'Abrir a pasta': 'Open the folder',
  'Abrir o instalador': 'Open the installer',
  'Baixar no navegador': 'Download in the browser',
  'Ao fechar o app': 'When I close the app',
  'mudança': 'change',
  'mudanças': 'changes',
  'Ao abrir o app, a verificação espera cerca de 1 minuto para não pesar a abertura.': 'When the app opens, the check waits about 1 minute so that opening stays quick.',
  'Deixa a versão nova pronta. Instalar continua sendo escolha sua.': 'Gets the new version ready. Installing it is still up to you.',
  'Consulta as releases públicas no GitHub e confere o arquivo antes de instalar.': 'Reads the public releases on GitHub and checks the file before installing it.',
  'As mais populares de cada artista. Sem ranking, as que você mais ouve.':
      'The most popular ones of each artist. Without a ranking, the ones you hear the most.',
  'Notas de todas as versões': 'Notes of every version',
  'Verificar sozinho': 'Check by itself',
  'Nunca': 'Never',
  'Agora não': 'Not now',
  'Todo mês': 'Every month',
  'Sua opinião': 'Your opinion',
  'Responder à pesquisa': 'Take the survey',
  'Copiar informações para o relato': 'Copy information for a report',
  'Escrever no GitHub': 'Write on GitHub',
  'Ver versão': 'See version',
  'As informações têm versão, sistema, tamanho da biblioteca e tipos de fonte. Sem nomes de músicas nem contas.':
      'The information has the version, the system, the size of the library and the kinds of source. No song names or accounts.',
  'Consulta as releases públicas no GitHub. O download e a instalação são manuais.':
      'Checks public GitHub releases. Download and installation are manual.',
  'Verificar atualização': 'Check for updates',
  'Verificando…': 'Checking…',
  'Versão indisponível': 'Version unavailable',
  'Versão e atualizações': 'Version and updates',
  'Opções das letras': 'Lyrics options',
  'Como funciona esta fonte': 'How this source works',
  'Sua fila': 'Your queue',
  'Ir para a faixa atual': 'Go to current track',
  'Salvar playlist': 'Save playlist',
  'Opções da playlist': 'Playlist options',
  'Solte aqui para adicionar ao final': 'Drop here to append to queue',
  'Pausado': 'Paused',
  'Falhou': 'Failed',
  'Pendente': 'Pending',
  'Baixando': 'Downloading',
  'Apenas letras': 'Lyrics only',
  'Sua música, do seu jeito.': 'Your music, your way.',
  'Licenças, privacidade e informações técnicas':
      'Licenses, privacy and technical information',
  'Conta OneDrive conectada': 'OneDrive account connected',
  'Faixas no catálogo': 'Tracks in catalog',
  'Faixas processadas': 'Tracks processed',
  'Com capa': 'With cover',
  'Sem capa': 'Without cover',
  'Detalhes dos metadados': 'Metadata details',
  'Tags embutidas': 'Embedded tags',
  'Metadados do serviço ou catálogo': 'Service or catalog metadata',
  'Sem artista identificado': 'Without an identified artist',
  'Sem álbum informado': 'Without an album',

  'Atualizar letras': 'Refresh lyrics',
  'Busca online de letras · LRCLIB / lyrics.ovh':
      'Online lyrics fallback · LRCLIB / lyrics.ovh',
  'Quando a música não tem letra, busca no LRCLIB e no lyrics.ovh. Envia só artista, título, álbum e duração. Não funciona no modo offline.':
      'When a song has no lyrics, looks them up on LRCLIB and lyrics.ovh. Sends only artist, title, album and duration. Does not work in offline mode.',

  'Fila inteligente': 'Intelligent queue',
  'Modo da fila inteligente': 'Intelligent queue mode',
  'Smart Flow': 'Smart Flow',
  'Modo do Smart Flow': 'Smart Flow mode',
  'Dose dupla': 'Double shot',
  'Fã do artista': 'Artist fan',
  'Da era': 'Era enthusiast',
  'Era': 'Era',
  'Continua ao terminar a fila, considerando seus artistas, gêneros e épocas. Suas escolhas têm mais peso.':
      'Continues when the queue ends, considering its artists, genres and eras. Your choices carry more weight.',
  'Intercala sugestões entre as músicas da fila. Não altera a playlist salva.':
      'Inserts suggestions between queued songs. Your saved playlist stays unchanged.',
  'Forma duplas do mesmo artista, preservando as duplas que já existem.':
      'Pairs songs by the same artist, keeping existing pairs.',
  'Prioriza os artistas da fila e artistas semelhantes. Sem similaridade disponível, usa os gêneros locais.':
      'Prioritizes queued and similar artists. Uses local genres when similarity is unavailable.',
  'Intercala músicas da mesma década, priorizando artistas semelhantes.':
      'Inserts songs from the same decade, prioritizing similar artists.',
  'Insere uma música aleatória entre as faixas escolhidas por você.':
      'Inserts a random song between your chosen tracks.',
  'Use os dois recursos juntos ou separadamente. As sugestões usam sua biblioteca e pausam durante a repetição.':
      'Use both features together or separately. Suggestions use your library and pause during repeat.',

  'Duração da transição': 'Transition duration',
  'Estilo da transição': 'Transition style',
  'Suave': 'Smooth',
  'O app escolhe uma transição de até 6 segundos conforme a duração das faixas e ajusta o ponto quando a análise está disponível.':
      'The app chooses a transition of up to 6 seconds based on track lengths and adjusts the timing when analysis is available.',
  'Sobrepõe as músicas sem alterar o volume. Exige análise compatível e equalizador desativado.':
      'Overlaps songs without changing their volume. Requires compatible analysis and the equalizer turned off.',
  'Ajusta o ponto da transição quando possível. Nos demais casos, usa a duração escolhida.':
      'Adjusts the transition timing when possible. Otherwise, uses the selected duration.',
  'Reduz o volume da música atual enquanto a próxima entra.':
      'Fades out the current song while fading in the next.',
  'Álbuns em ordem sequencial mantêm a passagem original entre faixas.':
      'Albums played in sequential order keep their original transitions.',
  'Como funciona': 'How it works',
  'A análise de início e final está disponível para arquivos WAV locais compatíveis. O automático usa a duração das músicas quando não pode analisá-las. Mix only é ignorado quando a sobreposição não pode ser validada.':
      'Start and end analysis is available for compatible local WAV files. Automatic mode uses song lengths when analysis is unavailable. Mix only is skipped when overlap cannot be validated.',
  'Continuar após o fim da fila': 'Continue after the queue ends',
  'Acrescenta músicas da sua biblioteca conforme o modo escolhido.':
      'Adds songs from your library using the selected mode.',
  'Você também pode trocar o modo pelo botão Play contínuo na barra de reprodução.':
      'You can also switch modes using the Continuous play button in the playback bar.',
  'Importar perfil AutoEQ': 'Import AutoEQ profile',
  'Importar AutoEQ': 'Import AutoEQ',
  'A pré-amplificação pode ser reduzida para evitar saturação. O arquivo original será preservado.':
      'Preamp gain may be reduced to prevent clipping. The original file will be preserved.',
  'Salvar e selecionar': 'Save and select',
  'Perfil por dispositivo de saída': 'Profile per output device',
  'Troca o equalizador quando a saída padrão do sistema muda.':
      'Switches the equalizer when the system default output changes.',
  'Saída atual': 'Current output',
  'Não identificada': 'Not identified',
  'Perfil desta saída': 'Profile for this output',
  'Sem equalização': 'No equalization',
  'Escolha a saída no sistema e associe um perfil aqui. Saídas sem associação ficam sem equalização.':
      'Choose the output in your system and assign a profile here. Outputs without an assigned profile use no equalization.',
  'Perfil AutoEQ com filtros paramétricos e proteção de ganho.':
      'AutoEQ profile with parametric filters and gain protection.',
  'O perfil é aplicado integralmente. Os presets de cinco bandas continuam disponíveis.':
      'The complete profile is applied. Five-band presets remain available.',
  'Não foi possível identificar a saída de áudio.':
      'Could not identify the audio output.',
  'O perfil desta saída está indisponível. Equalização desativada.':
      'The profile for this output is unavailable. Equalization is off.',
  'Não foi possível importar o perfil AutoEQ.':
      'Could not import the AutoEQ profile.',
  'Mesmo gênero': 'Same genre',
  'Desativado': 'Disabled',
  'Transição entre faixas': 'Track transition',
  'Mix only exige análise local disponível e equalizador desativado.':
      'Mix only requires available local analysis and a disabled equalizer.',
  'Preserva a reprodução sequencial do álbum.':
      'Preserves sequential album playback.',
  'Modo de transição': 'Transition mode',
  'Arraste faixas para a fila.': 'Drag tracks into the queue.',
  'Modo do play contínuo': 'Continuous play mode',
  'Ao terminar a fila, acrescenta faixas da biblioteca conforme o modo escolhido.':
      'When the queue ends, adds library tracks using the selected mode.',
  'Smart fades analisa WAV PCM de 16 bits e usa a duração escolhida nos demais formatos. Mix only sobrepõe sem ajustar volume apenas quando a análise permite.':
      'Smart fades analyzes 16-bit PCM WAV and uses the selected duration for other formats. Mix only overlaps without volume adjustment when analysis permits.',
  'Enviar novos favoritos ao Last.fm': 'Send new favorites to Last.fm',
  'Ao favoritar uma faixa no app, marcar também no Last.fm conectado. Desfavoritar no app não remove o favorito no Last.fm.':
      'Favoriting a track in the app also loves it on the connected Last.fm account. Unfavoriting in the app does not remove the Last.fm love.',
  'Novos favoritos serão enviados ao Last.fm conectado.':
      'New favorites will be sent to the connected Last.fm account.',
  'Favorito salvo no app. Conecte o Last.fm para enviar novos favoritos.':
      'Favorite saved in the app. Connect Last.fm to send new favorites.',
  'Faixas sem artista ou título não foram enviadas ao Last.fm.':
      'Tracks missing an artist or title were not sent to Last.fm.',
  'Favoritos aguardando envio ao Last.fm.':
      'Favorites waiting to be sent to Last.fm.',
  'Favorito salvo no app; não foi possível agendar o envio ao Last.fm.':
      'Favorite saved in the app; could not queue it for Last.fm.',
  'Favoritos enviados ao Last.fm.': 'Favorites sent to Last.fm.',
  'Reconecte o Last.fm para enviar os favoritos pendentes.':
      'Reconnect Last.fm to send pending favorites.',
  'O envio ao Last.fm ficou pendente e será tentado de novo.':
      'Sending to Last.fm is pending and will be retried.',
  'Ative a extensão AppIndicator do Ubuntu para usar a bandeja.':
      'Enable the Ubuntu AppIndicator extension to use the tray.',

  'Mix local do artista': 'Local artist mix',
  'Mix local do item': 'Local item mix',
  'artistas relacionados': 'related artists',
  'Seleção feita na sua biblioteca, por gêneros e participações.':
      'Picked from your library by genres and guest appearances.',
  'Sem faixas parecidas disponíveis. Continuando com o mesmo artista ou item.':
      'No similar tracks available. Continuing with the same artist or item.',
  'Falta uma chave válida do Last.fm. Usando os dados da sua biblioteca.':
      'A valid Last.fm key is missing. Using data from your library.',
  'Last.fm indisponível. Dados salvos ou recomendações locais usados quando possível.':
      'Last.fm is unavailable. Saved data or local recommendations are used when possible.',
  'Last.fm não retornou recomendações. Correspondência local tentada automaticamente.':
      'Last.fm returned no recommendations. Local matching was attempted automatically.',
  'Iniciar rádio a partir deste item': 'Start radio from this item',
  'Mix do item': 'Item mix',
  'Rádio do item': 'Item radio',
  'Rádio local do item': 'Local item radio',
  'Artista de referência': 'Seed artist',
  'Nenhum artista parecido com faixas na sua biblioteca. Use o Mix de artista.':
      'No similar artist with tracks in your library. Use Artist mix.',
  'Rádio local do artista': 'Local artist radio',
  'Usar rádio local': 'Use local radio',
  'Atualizar Last.fm': 'Refresh Last.fm',
  'artistas similares': 'similar artists',
  'na sua biblioteca': 'in your library',
  'Usa todas as fontes visíveis. A busca e os filtros da página não contam aqui; o modo offline conta.':
      'Uses every visible source. The search and filters of the page do not count here; offline mode does.',
  'Recomendações locais por gêneros e participações; não são similaridade do Last.fm.':
      'Local recommendations from shared genres and artist credits; not Last.fm similarity.',
  'Usando artistas similares salvos.': 'Using saved similar artists.',
  'Configure uma chave de API Last.fm válida para buscar artistas similares.':
      'Configure a valid Last.fm API key to fetch similar artists.',
  'Last.fm temporariamente indisponível. Recomendações salvas continuam disponíveis; tente Atualizar Last.fm ou rádio local.':
      'Last.fm is temporarily unavailable. Saved recommendations remain usable; try Refresh Last.fm or local radio.',
  'Modo offline: só artistas parecidos já salvos e sugestões da sua biblioteca.':
      'Offline mode: only saved similar artists and suggestions from your library.',
  'Last.fm não retornou artistas similares. Tente rádio local ou mix de artista.':
      'Last.fm returned no similar artists. Try local radio or Artist mix.',
  'Sobre': 'About',
  'Sobre o Music Time': 'About Music Time',
  'Player para músicas do computador, da rede e de servidores de mídia.':
      'A player for music on your computer, on your network and on media servers.',
  'Design e desenvolvimento: Gilvando Souza':
      'Design and development: Gilvando Souza',
  'Projeto pessoal desenvolvido com design engineering e assistência de IA.':
      'A personal project built with design engineering and AI assistance.',
  'Código no GitHub': 'Source on GitHub',
  'Site do Music Time': 'Music Time website',
  'Versões e notas': 'Releases and notes',
  'Relatar um problema': 'Report an issue',
  'Licença MIT · componentes de terceiros possuem suas próprias licenças.':
      'MIT license · third-party components have their own licenses.',
  'Construído com Flutter, Dart, MediaKit/libmpv e SQLite.':
      'Built with Flutter, Dart, MediaKit/libmpv and SQLite.',
  'Dados e biblioteca ficam no seu dispositivo. Conexões opcionais consultam os serviços configurados; backups não são enviados ao GitHub.':
      'Your data and library stay on your device. Optional connections contact configured services; backups are not sent to GitHub.',
  'OneDrive e Google Drive são opcionais e só funcionam com o seu próprio ID de aplicativo. Para usar, ligue Nuvem com ID próprio em Fontes e biblioteca. A disponibilidade depende das regras de cada provedor.':
      'OneDrive and Google Drive are optional and only work with your own application ID. To use them, turn on Cloud with your own ID in Sources and library. Availability depends on each provider’s policies.',
  'Nuvem com ID próprio': 'Cloud with your own ID',
  'Mostra OneDrive e Google Drive em Adicionar fonte. O app não tem ID próprio: você cria o seu, de graça, no site da Microsoft ou do Google.':
      'Shows OneDrive and Google Drive in Add source. The app has no ID of its own: you create yours, for free, on the Microsoft or Google website.',
  'As fontes que você já tem continuam na lista, sincronizando.':
      'The sources you already have stay in the list and keep synchronizing.',
  'Guia passo a passo': 'Step by step guide',
  'Não foi possível salvar.': 'Could not save.',
  'Já há um segredo salvo para este ID. Deixe vazio para usá-lo.':
      'There is already a secret saved for this ID. Leave it empty to use it.',
  'Apoiar o Music Time': 'Support Music Time',
  'O app é gratuito e igual para todos. Se ele é útil para você, sua contribuição ajuda no desenvolvimento. É voluntária e não libera nenhuma função.':
      'The app is free and the same for everyone. If it is useful to you, your contribution helps its development. It is voluntary and does not unlock anything.',
  'Abrir o PayPal': 'Open PayPal',
  'O pagamento acontece no site do PayPal, no navegador. O app não recebe nem guarda dados de pagamento.':
      'The payment happens on the PayPal website, in the browser. The app does not receive or keep payment data.',
  'Licenças de terceiros': 'Third-party licenses',
  'Avisos legais': 'Legal notices',
  'Configurar provedores': 'Provider setup',
  'Não foi possível abrir o navegador.': 'Could not open the browser.',
  'Estatísticas': 'Statistics',
  'Somente capa': 'Cover only',
  'Somente letras': 'Lyrics only',
  'Espaçamento entre seções': 'Section spacing',
  'Faixas em destaque': 'Top tracks',
  'Consultando ranking do Last.fm…': 'Loading Last.fm ranking…',
  'Ranking do Last.fm, complementado pelas reproduções locais.':
      'Last.fm ranking, completed with local play counts.',
  'Escolha o artista do mix': 'Choose the mix artist',
  'Ordenadas pelas reproduções na sua biblioteca.':
      'Ordered by plays in your library.',
  'Prévia dos textos, menus e campos.':
      'Preview of text, menus and fields.',
  'Fonte primária': 'Primary font',
  'Fonte secundária': 'Secondary font',
  'A fonte primária é usada nos títulos; a secundária, nos textos, menus e campos.':
      'The primary font is used for headings; the secondary font is used for text, menus and fields.',
  'As fontes do Google Fonts estão incluídas no app; Segoe UI, Arial, Verdana, Georgia, Times New Roman e Consolas dependem do sistema. Funnel Display, Syne e Unbounded são só para títulos.':
      'The Google Fonts are bundled with the app; Segoe UI, Arial, Verdana, Georgia, Times New Roman and Consolas depend on your system. Funnel Display, Syne and Unbounded are for titles only.',
  'Selecione biblioteca ou playlists para incluir capas.':
      'Select library or playlists to include covers.',
  'Imagem compartilhada inválida.': 'Invalid shared cover.',
  'Backup excede 128 MB.': 'Backup exceeds 128 MB.',
  'Duração desconhecida': 'Unknown duration',
  'Faixas a adicionar': 'Tracks to add',
  'Limite': 'Limit',
  'Geral e aparência': 'General and appearance',
  'Cache e offline': 'Cache and offline',
  'Backup e avançado': 'Backup and advanced',
  'Restaurar configurações gerais': 'Reset general settings',
  'Restaurar interface e player': 'Reset interface and player',
  'Espaçamento dos ícones': 'Icon spacing',
  'Limpeza de cache': 'Cache cleanup',
  'Extra pequeno': 'Extra Small',
  'Faixas aguardando pré-carregamento': 'Preloaded tracks',
  'Retenção': 'Retention',
  '30 dias': '30 days',
  'Fontes e IDs de aplicativo': 'Sources and application IDs',
  'Credenciais e sessões': 'Credentials and sessions',
  'Senha do backup': 'Backup password',
  'Confirmar senha': 'Confirm password',
  'Importar dados do backup': 'Import backup data',
  'Criptografar com senha': 'Encrypt with password',
  'Escolha o conteúdo. Músicas e downloads físicos não são incluídos.':
      'Choose the content. Music files and physical downloads are not included.',
  'Os itens selecionados serão importados sem apagar os demais dados. Playlists serão adicionadas como cópias.':
      'Selected items will be imported without deleting other data. Playlists will be added as copies.',
  'Capas são opcionais para reduzir o tamanho. Sessões podem expirar; reconexão pode ser necessária em outro computador.':
      'Covers are optional and make the file larger. On another computer you may have to sign in again.',
  'Use pelo menos 12 caracteres. A senha não é salva e não pode ser recuperada.':
      'Use at least 12 characters. The password is not saved and cannot be recovered.',
  'Backup exportado. Guarde o arquivo e a senha em um local seguro.':
      'Backup exported. Keep the file and password in a safe place.',
  'Escolha biblioteca, playlists, favoritos, histórico, fila, preferências e fontes. Capas são opcionais. Credenciais exigem um backup criptografado com senha. Músicas e downloads físicos não são incluídos.':
      'Choose your library, playlists, favorites, history, queue, preferences and sources. Covers is optional. Credentials require a password-encrypted backup. Music files and physical downloads are not included.',
  'Credenciais exigem fontes e senha de pelo menos 12 caracteres.':
      'Credentials require source settings and a password of at least 12 characters.',
  'Capas excedem 64 MB. Exporte sem capas; elas podem ser coletadas novamente.':
      'Covers exceeds 64 MB. Export without covers; images can be collected again.',
  'Backup excede 128 MB. Exporte sem capas.':
      'Backup exceeds 128 MB. Export without covers.',
  'Senha incorreta ou backup danificado.':
      'Incorrect password or damaged backup.',
  'Cabeçalho de backup inválido.': 'Invalid backup header.',
  'Backup expandido excede 384 MB.': 'Expanded backup exceeds 384 MB.',
  'Configuração de fonte inválida.': 'Invalid source configuration.',
  'Formato de backup inválido.': 'Invalid backup format.',
  'Restaure fontes junto com as credenciais.':
      'Restore sources together with credentials.',
  'Configuração de criptografia incompatível ou senha ausente.':
      'Unsupported encrypted backup or missing password.',
  'Credenciais inválidas ou sem criptografia.':
      'Unencrypted or invalid credentials.',
  'Seção de backup indisponível.': 'Unavailable backup section.',
  'Referências de backup inválidas.': 'Invalid backup references.',

  'Prévia de design': 'Design review',
  'Perfil temporário com coleção de demonstração':
      'Temporary profile with a demonstration collection',
  'Todas as músicas': 'All music',
  'Somente offline': 'Offline only',
  'Remover esta fonte?': 'Remove this source?',
  'As faixas desta fonte saem da biblioteca, com favoritos, histórico, downloads e cache. Nas playlists elas ficam como não encontradas. Os arquivos originais e as faixas que também estão em outra fonte continuam.':
      'The tracks of this source leave the library, with their favorites, history, downloads and cache. In playlists they show as not found. Original files and tracks that are also in another source stay.',
  'Somente áudios da pasta selecionada e das subpastas serão analisados.':
      'Only audio in the selected folder and its subfolders will be scanned.',
  'Não foi possível carregar as pastas. Confira a conexão e tente novamente.':
      'Could not load folders. Check the connection and retry.',
  'Nenhuma subpasta. Você pode selecionar esta pasta.':
      'No subfolders. You can select this folder.',
  'Aguarde o fim da sincronização.': 'Wait for sync to finish.',
  'Selecione uma pasta musical.': 'Select a music folder.',
  'Pause a reprodução antes de remover esta fonte.':
      'Pause playback before removing this source.',
  'Pare a reprodução e aguarde os downloads antes de remover esta fonte.':
      'Stop playback and wait for downloads before removing this source.',
  'Meu Drive': 'My Drive',
  'Mix de artista': 'Artist mix',
  'Rádio do artista': 'Artist radio',
  'A partir de': 'From',
  'Ainda não ouvida': 'Not heard yet',
  'As que mais ouço': 'The ones I play most',
  'Automática': 'Automatic',
  'Escolhendo as músicas…': 'Choosing the songs…',
  'Escolher música': 'Choose a song',
  'Gerada': 'Made for you',
  'Gerar de novo': 'Make again',
  'Gerar playlist': 'Make a playlist',
  'Exportar':
      'Export',
  'Para o ListenBrainz':
      'For ListenBrainz',
  'As músicas que você ouviu, prontas para importar na sua conta':
      'The songs you heard, ready to import into your account',
  'Planilha (CSV)':
      'Spreadsheet (CSV)',
  'Os números desta tela, para abrir no Excel ou Planilhas':
      'The numbers of this page, to open in Excel or Sheets',
  'O que incluir':
      'What to include',
  'Só o que falta na sua conta':
      'Only what your account is missing',
  'Tudo o que tocou aqui':
      'Everything played here',
  'O que já foi enviado ao ListenBrainz fica de fora.':
      'What was already sent to ListenBrainz is left out.',
  'O que já está na conta pode aparecer duas vezes.':
      'What is already in the account may show up twice.',
  'Não foi possível preparar o arquivo.':
      'The file could not be prepared.',
  'Não foi possível salvar o arquivo.':
      'The file could not be saved.',
  'Salvar arquivo':
      'Save file',
  'Arquivo salvo':
      'File saved',
  'Abrir o ListenBrainz':
      'Open ListenBrainz',
  'Falta enviar. Abra a página de importar do ListenBrainz, entre na sua conta e escolha este arquivo. O Music Time não envia nada sozinho.':
      'It still has to be sent. Open the import page of ListenBrainz, sign in and choose this file. Music Time sends nothing by itself.',
  'Trocar música': 'Swap song',
  'Outras versões': 'Other versions',
  'Outra música': 'Another song',
  'Você só tem esta versão': 'You only have this version',
  'Músicas da biblioteca': 'Songs of the library',
  'Não foi possível ler a biblioteca.': 'The library could not be read.',
  'Voltar à anterior': 'Back to the previous one',
  'Trocar versão': 'Swap version',
  'Trocar versões': 'Swap versions',
  'Importar arquivo': 'Import a file',
  'Juntar as duas': 'Put both together',
  'Juntar playlists': 'Join playlists',
  'Mais ouvidas': 'Most played',
  'Mais populares': 'Most popular',
  'Manter as favoritas': 'Keep favorites',
  'Manter': 'Keep',
  'Mantém o nome, a capa, a favorita e o arquivo na pasta.': 'Keeps the name, the cover, the favorite and the file in the folder.',
  'Menos': 'Less',
  'Mix das mais ouvidas': 'Mix of the most played',
  'Mix de favoritas': 'Mix of favorites',
  'Mix': 'Mix',
  'Nenhuma música disponível para esta escolha.': 'No songs available for this choice.',
  'No máximo 3 por artista parecido': 'At most 3 of each similar artist',
  'Não foi possível gerar a playlist.': 'Could not make the playlist.',
  'Outro': 'Another',
  'Poucas de cada artista': 'Few of each artist',
  'De quando e de quem': 'From when and by whom',
  'O que pegar': 'What to take',
  'Período': 'Period',
  'Humor': 'Mood',
  'Todos os artistas': 'All artists',
  'Só o que toca offline': 'Only what plays offline',
  'Quantidade': 'How many',
  'Refazer mixes e rádios': 'Redo mixes and radios',
  'Rádio': 'Radio',
  'Salvar como outra': 'Save as another',
  'Segue regras e se atualiza sozinha.': 'Follows rules and updates itself.',
  'Sem versões repetidas': 'No repeated versions',
  'Substituir as músicas': 'Replace the songs',
  'Substituir esta playlist?': 'Replace this playlist?',
  'Substituir': 'Replace',
  'Trocar esta música': 'Swap this song',
  'Título ou artista': 'Title or artist',
  'Um mix ou uma rádio, com base no que você ouve.': 'A mix or a radio, based on what you listen to.',
  'Vazia': 'Empty',
  'Você escolhe cada música.': 'You choose each song.',
  'Você já tem essa playlist': 'You already have this playlist',
  'Soltar': 'Release',
  'Manter ao gerar de novo': 'Keep when making again',
  'Escolha de onde vêm as músicas.': 'Choose where the songs come from.',
  'continuam': 'stay',
  'entram': 'enter',
  'saem': 'leave',
  'Sai': 'Leaves',
  'Nova': 'New',
  'Hoje': 'Today',
  'Escolher artista': 'Choose an artist',
  'música no total': 'song in total',
  'músicas no total': 'songs in total',
  'Rádio, com parecidos': 'Radio, with similar artists',
  'favorita': 'favorite',
  'favoritas': 'favorites',
  'Juntar': 'Join',
  'playlists': 'playlists',
  'Nenhuma das selecionadas é um mix ou uma rádio.':
      'None of the selected ones is a mix or a radio.',
  'Refazer playlist':
      'Redo playlist',
  'Refazer': 'Redo',
  'A mesma música': 'The same song',
  'Adicionadas por último': 'Added last',
  'Adicionar músicas': 'Add songs',
  'Alternadas': 'In turns',
  'Ao vivo, remaster e acústico.': 'Live, remaster and acoustic.',
  'Copiar para': 'Copy to',
  'Descartar': 'Discard',
  'Embaralhar': 'Shuffle',
  'Embaralhar sem repetir artista seguido': 'Shuffle without the same artist twice in a row',
  'Esta playlist está vazia.': 'This playlist is empty.',
  'Excluir as originais': 'Delete the original ones',
  'Fica': 'Stays',
  'Fora da biblioteca': 'Not in the library',
  'Incluir outras versões': 'Include other versions',
  'Juntar playlist': 'Join a playlist',
  'Já está na playlist': 'Already in the playlist',
  'Limpar repetidas': 'Clean repeated songs',
  'Mais ouvidas primeiro': 'Most played first',
  'Músicas, álbuns, artistas ou playlists': 'Songs, albums, artists or playlists',
  'Nada encontrado.': 'Nothing found.',
  'Ordenar': 'Order',
  'Outra playlist': 'Another playlist',
  'Outra versão da mesma música': 'Another version of the same song',
  'Para o fim': 'To the end',
  'Para o topo': 'To the top',
  'Playlist nova': 'New playlist',
  'Playlists': 'Playlists',
  'Repetida': 'Repeated',
  'Salvar em': 'Save in',
  'Sugestões': 'Suggestions',
  'Tirar': 'Take out',
  'Tirar repetidas': 'Without repeated songs',
  'Uma depois da outra': 'One after the other',
  'editando': 'editing',
  'repetida': 'repeated',
  'repetidas': 'repeated',
  'Editar playlist': 'Edit playlist',
  'Recuperar uma playlist':
      'Recover a playlist',
  'Recuperar do backup':
      'Recover from the backup',
  'Não foi possível ler as playlists do backup.':
      'Could not read the playlists of the backup.',
  'Como outra':
      'As another',
  'Recuperar':
      'Recover',
  'Excluída':
      'Deleted',
  'Igual':
      'Equal',
  'Comparando as playlists…':
      'Comparing the playlists…',
  'Reproduzir as disponíveis':
      'Play the available ones',
  'Playlist automática':
      'Automatic playlist',
  'As 50 mais ouvidas':
      'The 50 most played',
  'Os últimos 30 dias':
      'The last 30 days',
  'Em ordem aleatória':
      'In random order',
  'Sem tocar há 6 meses':
      'Not played for 6 months',
  'Ainda sem reprodução':
      'Not played yet',
  'Regras próprias':
      'Your own rules',
  'Gênero, ano, reproduções e mais':
      'Genre, year, plays and more',
  'Atualizar sozinha':
      'Update by itself',
  'Desligado, vira uma playlist comum com as músicas de hoje.':
      'Off, it becomes an ordinary playlist with the songs of today.',
  'Definir regras':
      'Set the rules',
  'O mês em música': 'The month in music',
  'Gerar capa':
      'Generate cover',
  'Não foi possível trocar a capa.':
      'Could not change the cover.',
  'Capa da playlist':
      'Playlist cover',
  'Modelo':
      'Model',
  'Cor':
      'Color',
  'Outra':
      'Another',
  'Número de músicas':
      'Number of songs',
  'Usar uma imagem':
      'Use a picture',
  'Salvar PNG':
      'Save PNG',
  'Usar esta capa':
      'Use this cover',
  'Trocar a imagem da pasta?':
      'Replace the picture in the folder?',
  'Na pasta':
      'In the folder',
  'Quatro capas':
      'Four covers',
  'Imagem':
      'Picture',
  'Editar':
      'Edit',
  'Não foi possível salvar a imagem.':
      'Could not save the image.',
  'Fora dos mixes e rádios': 'Out of mixes and radios',
  'Não usar em mixes e rádios': 'Do not use in mixes and radios',
  'Voltar a usar em mixes e rádios': 'Use in mixes and radios again',
  'Voltar a usar': 'Use again',
  'Nada está fora dos mixes e rádios.': 'Nothing is out of mixes and radios.',
  'Continuam na biblioteca, nas playlists e nas buscas.': 'They stay in the library, in playlists and in searches.',
  'Mixes e rádios': 'Mixes and radios',
  'Tamanho do mix de artista': 'Artist mix size',
  'Tamanho da rádio do artista': 'Artist radio size',
  'Informe um número de 1 a 500': 'Enter a number from 1 to 500',
  'De 1 a 500 faixas. Vale para os próximos mixes e rádios; o Play contínuo tem ajustes próprios.':
      'From 1 to 500 tracks. Applies to the next mixes and radios; Continuous play has its own settings.',
  'Só faixas disponíveis da biblioteca, incluindo participações e créditos de álbum.':
      'Only available library tracks, including guest appearances and album credits.',
  'Sem artistas similares com faixas elegíveis na biblioteca. Confira o Last.fm ou use Mix de artista.':
      'No similar artists with eligible library tracks. Check Last.fm or use Artist mix.',
  'Sem faixas disponíveis deste artista.':
      'No available tracks by this artist.',
  'Usar Mix de artista': 'Use Artist mix',
  'Não foi possível criar a seleção. Tente novamente.':
      'Could not create the selection. Try again.',
  'Artistas da biblioteca, ordenados por favoritos e histórico quando disponíveis.':
      'Library artists, ordered by favorites and listening history when available.',
  'Pesquisar artistas': 'Search artists',
  'solicitadas': 'requested',
  'Resumo da importação': 'Import summary',
  'Importadas': 'Imported',
  'Importadas com pendências': 'Imported with pending items',
  'Falhas': 'Failures',
  'Não foi possível ler o arquivo': 'Cannot read file',
  'Playlist inválida ou não suportada': 'Invalid or unsupported playlist',
  'localizados': 'found',
  'itens não encontrados': 'items not found',
  'resolvidos': 'resolved',
  'Item pendente': 'Unresolved item',
  'Item não encontrado': 'Item not found',
  'Referência original': 'Original reference',
  'Localizar na biblioteca': 'Find in library',
  'Itens ausentes': 'Missing items',
  'Tentar resolver novamente': 'Retry resolution',
  'Sem faixas reproduzíveis. Os itens pendentes foram preservados.':
      'No playable tracks. Pending items are preserved.',
  'Nenhum item pendente': 'No pending items',
  'Adicione faixas a esta playlist.': 'Add tracks to this playlist.',
  'Gerar novamente': 'Regenerate',
  'Salvar como playlist': 'Save as playlist',
  'Visualizar seleção': 'Preview selection',
  'Ações da seleção de artista': 'Selection actions',
  'Lendo arquivo': 'Reading file',
  'Salvando playlist': 'Saving playlist',
  'Concluído': 'Completed',
  'Não foi possível salvar a playlist': 'Cannot save playlist',
  'Vincule as referências remotas não suportadas a faixas da biblioteca antes de exportar.':
      'Link unsupported remote references to library tracks before exporting.',
  'URLs temporárias não podem ser exportadas.':
      'Temporary URLs cannot be exported.',
  'Um item pendente não tem referência exportável.':
      'An unresolved item has no exportable reference.',
  'Referência remota não suportada. Localize uma faixa da biblioteca.':
      'Unsupported remote reference. Link a library track.',
  'Há tarefas em andamento': 'Background tasks are running',
  'Não foi possível concluir o salvamento':
      'Saving could not be completed',
  'A fila ou posição mais recente pode não ser salva. Deseja sair mesmo assim?':
      'The latest queue or playback position may not be saved. Exit anyway?',
  'Sair interrompe as tarefas em andamento. Downloads incompletos poderão ser tentados novamente; sincronizações poderão ser retomadas. Deseja sair mesmo assim?':
      'Exiting interrupts background tasks. Incomplete downloads can be retried and sync can be resumed. Exit anyway?',
  'Manter aberto': 'Keep open',
  'Sair mesmo assim': 'Exit anyway',
  'Carregando biblioteca': 'Loading library',
  'Sincronização local': 'Local sync',
  'Sincronização ou conexão de fontes': 'Source sync or connection',
  'Pré-carregamento de áudio': 'Audio preloading',
  'Salvando configurações': 'Saving settings',
  'Otimização de capas': 'Cover optimization',
  'Armazenamento das capas': 'Cover storage',
  'Otimizar armazenamento das capas?': 'Optimize cover storage?',
  'Capas idênticas serão compartilhadas sem perder qualidade. A conversão é feita em lotes e pode ser interrompida. Ao final, a compactação reduz o arquivo do banco e precisa de espaço temporário em disco, que pode chegar a duas vezes o tamanho do banco atual. Músicas originais e preferências são preservadas.':
      'Identical covers will be shared without losing quality. Conversion runs in batches and can be interrupted. Final compaction shrinks the database file and requires temporary disk space, which may be as large as twice the current database. Original music and preferences are preserved.',
  'Novas capas idênticas são armazenadas uma única vez. Otimize para converter as capas antigas e recuperar espaço no banco.':
      'New identical covers are stored once. Optimize to convert older covers and reclaim database space.',
  'Aguarde as tarefas de sincronização e downloads antes de otimizar.':
      'Wait for sync and download tasks before optimizing.',
  'Otimizar': 'Optimize',
  'Otimizar capas e compactar banco':
      'Optimize covers and compact database',
  'Interromper após este lote': 'Stop after this batch',
  'Compactando banco…': 'Compacting database…',
  'Otimizando capas…': 'Optimizing covers…',
  'Otimização interrompida. Você pode continuar depois; capas já convertidas foram preservadas.':
      'Optimization stopped. You can continue later; converted covers have been preserved.',
  'Capas compartilhadas e banco compactado.':
      'Covers shared and database compacted.',
  'Não foi possível concluir a otimização. Confira o espaço livre e tente novamente. As capas já convertidas foram preservadas.':
      'Optimization could not be completed. Check free disk space and try again. Converted covers have been preserved.',
  'Minimalista': 'Minimalist',
  'Galeria': 'Gallery',
  'Foco': 'Focus',
  'Página inicial': 'Home page',
  'Avançado': 'Advanced',
  'Conexão': 'Connection',
  'Importação': 'Import',
  'Progresso': 'Progress',
  'Ações': 'Actions',

  'Atualização dos dados': 'Data updates',
  'Pendências': 'Pending submissions',

  'Aparência e acessibilidade': 'Appearance and accessibility',
  'Interface e player': 'Interface and player',
  'Reprodução e áudio': 'Playback and audio',
  'Biblioteca e metadados': 'Library and metadata',
  'Fontes de música': 'Music sources',
  'Offline e armazenamento': 'Offline and storage',

  'Backup e manutenção': 'Backup and maintenance',
  'Janela e bandeja': 'Window and tray',
  'Tipografia': 'Typography',
  'Movimento e acessibilidade': 'Motion and accessibility',
  'Informações e painéis': 'Information and panels',
  'Barra do player': 'Player bar',
  'Letras — apresentação': 'Lyrics — presentation',
  'Fontes conectadas': 'Connected sources',
  'Visão geral': 'Overview',

  'Limpeza': 'Cleanup',
  'Buscar nas configurações': 'Search settings',
  'Restaurar apenas aparência e acessibilidade':
      'Reset appearance and accessibility only',
  'Restaurar Now Playing': 'Reset Now Playing',
  'Ao fechar a janela': 'When closing the window',
  'Ao minimizar a janela': 'When minimizing the window',
  'Manter na bandeja': 'Keep in tray',
  'Encerrar aplicativo': 'Exit application',
  'Manter na barra de tarefas': 'Keep in taskbar',
  'Identificação': 'Identification',
  'Controles': 'Controls',
  'Painéis e serviços': 'Panels and services',
  'Áudio e estrutura': 'Audio and structure',
  'Tamanho dos cards': 'Card size',
  'Pequeno': 'Small',
  'Médio': 'Medium',
  'Grande': 'Large',
  'Extra grande': 'Extra Large',
  'Maior': 'Larger',

  'Todos / Favoritos': 'All / Favorites',

  'Não foi possível pesquisar. Tente novamente.':
      'Could not search. Try again.',
  'Capas muito grandes': 'Extra Large covers',
  'Em reprodução': 'Now playing',
  'Disponibilidade da faixa': 'Track availability',
  'Download permanente': 'Permanent download',
  'Em cache': 'Cached',
  'Disponível por streaming': 'Available for streaming',
  'Ativar mudo': 'Mute',
  'Desativar mudo': 'Unmute',
  'Separador 1': 'Separator 1',
  'Separador 2': 'Separator 2',
  'Separador 3': 'Separator 3',
  'Resultados na biblioteca': 'Library results',
  'Abrir na biblioteca': 'Open in library',
  'Nenhum resultado.': 'No results.',

  'Não foi possível remover o download. A faixa pode estar em uso.':
      'Could not remove the download. The track may be in use.',
  'Remove esta cópia permanente de todas as seleções offline. A faixa continua no catálogo e nas playlists; originais e cache automático são preservados.':
      'Removes this permanent copy from all offline selections. The track stays in your catalog and playlists; originals and automatic cache are preserved.',
  'Remover download desta faixa': 'Remove this track download',
  'Mix iniciado.': 'Mix started.',
  'Não há faixas similares disponíveis na biblioteca.':
      'No similar tracks are available in your library.',
  'Criando mix...': 'Creating mix...',
  'Iniciar mix a partir deste item': 'Start mix from this item',
  'Português (Brasil)': 'Portuguese (Brazil)',
  'Inglês': 'English',
  'Reconectar': 'Reconnect',
  'Sem faixas correspondentes': 'No matching tracks',
  'Restaurar e reiniciar': 'Restore and restart',
  'Apagar e reiniciar': 'Erase and restart',
  'Renomear playlist': 'Rename playlist',
  'De 1 a 9999': 'From 1 to 9999',
  'Trocar capa': 'Change cover',
  'PNG ou JPEG de até 4 MB, para o álbum inteiro.':
      'PNG or JPEG up to 4 MB, for the whole album.',
  'Vale só no Music Time. O arquivo não muda.':
      'Only in Music Time. The file does not change.',
  'Deluxe, ao vivo, remaster': 'Deluxe, live, remaster',
  'Deluxe, ao vivo': 'Deluxe, live',
  'Restaurar originais': 'Restore originals',
  'Desmarcado, cada faixa mantém o seu.':
      'Unchecked, each track keeps its own.',
  'Vários valores': 'Several values',
  'Editar o álbum': 'Edit the album',
  'Faixas deste álbum': 'Tracks of this album',
  'Os dois viram um só no app. Os arquivos ficam onde estão.':
      'Both become one in the app. The files stay where they are.',
  'As músicas passam a aparecer em um só. Os arquivos não mudam.':
      'The songs appear under one. The files do not change.',
  'Buscar álbum': 'Search albums',
  'Buscar artista': 'Search artists',
  'Nada com esse nome.': 'Nothing with that name.',
  'Nova playlist': 'New playlist',
  'Já está': 'Already in',
  'Nunca tocou': 'Never played',
  'Toca neste computador': 'Plays on this computer',
  'Precisa de conexão': 'Needs a connection',
  'Faixa e disco': 'Track and disc',
  'Sem internet': 'Without internet',
  'As regras somem. As músicas continuam na biblioteca.':
      'The rules go away. The songs stay in the library.',
  'Regras que escolhem as faixas sozinhas.':
      'Rules that choose the tracks for you.',
  'Nenhuma playlist inteligente ainda. Crie uma com as músicas que você não ouve há meses, por exemplo.':
      'No smart playlist yet. Create one with the songs you have not heard for months, for example.',
  'Complete as regras': 'Complete the rules',
  'faixa agora': 'track now',
  'faixas agora': 'tracks now',
  'Todas as regras': 'All rules',
  'Qualquer regra': 'Any rule',
  'Sem limite': 'No limit',
  'As playlists do app continuam aqui. Quando a pasta voltar, o que mudou é acertado.':
      'The playlists of the app are still here. When the folder is back, what changed is matched.',
  'Tentar de novo': 'Try again',
  'Antes de começar': 'Before you start',
  'Nas que têm o mesmo nome, vale a da pasta. Se as músicas forem diferentes, a do app fica guardada como cópia.':
      'For those with the same name, the folder wins. If the songs differ, the one in the app is kept as a copy.',
  'Se desligar, continuam só aqui.': 'If off, they stay only here.',
  'Começar': 'Start',
  'As playlists do app e os arquivos de uma pasta ficam iguais.':
      'The playlists of the app and the files of a folder stay the same.',
  'Vai e volta': 'Both ways',
  'Dentro do OneDrive, as playlists chegam ao Symfonium no celular, e o que mudar lá volta para cá.':
      'Inside OneDrive, the playlists reach Symfonium on the phone, and what changes there comes back.',
  'Com a capa': 'With the cover',
  'A imagem com o mesmo nome do arquivo vira a capa.':
      'The picture with the name of the file becomes the cover.',
  'Nada some': 'Nothing is lost',
  'Se mudar nos dois lados, fica uma cópia.':
      'If both sides change, a copy is kept.',
  'Arraste para mudar a largura': 'Drag to change the width',
  'Arquivo': 'File',
  'Concluir': 'Done',
  'Trocar': 'Change',
  'vezes': 'times',
  'min': 'min',
  'Escolher': 'Choose',
  'capa ao lado': 'cover beside them',
  'capas ao lado': 'covers beside them',
  'Menu': 'Menu',
  'Recolher': 'Collapse',
  'Cartão colorido': 'Colored card',
  'Cartões coloridos': 'Colored cards',
  'Cartão de posições': 'Ranking card',
  'Cartões curtos': 'Short cards',
  'Com detalhes': 'With details',
  'Simples': 'Simple',
  'Capas': 'Covers',
  'Como mostrar': 'How to show it',
  'item': 'item',
  'itens': 'items',
  'Quantos itens': 'How many items',
  'Escondidas': 'Hidden',
  'Espaço entre as seções': 'Space between sections',
  'Nenhum': 'None',
  'Recolher barra lateral': 'Collapse sidebar',
  'Nenhuma faixa retornada pelo Last.fm': 'No tracks returned by Last.fm',
  'Mesclar com outro artista': 'Merge with another artist',
  'Informe um nome.': 'Enter a name.',
  'Imagens personalizadas': 'Custom images',
  'Fotos de artistas': 'Artist photos',
  'Expandir barra lateral': 'Expand sidebar',
  'Exibir lista': 'Show list',
  'Exibir grade': 'Show grid',
  'Downloads incompletos': 'Incomplete downloads',
  'Banco da biblioteca': 'Library database',
  'Arquivos locais': 'Local files',
  'Mais recentes primeiro': 'Newest first',
  'Caminho de imagem inseguro': 'Unsafe image path',
  'Redirecionamento inválido': 'Invalid redirect',
  'Imagem inválida': 'Invalid image',
  'Imagem muito grande': 'Image too large',
  'A fonte redirecionou para fora da origem autorizada.':
      'Source redirected outside its authorized origin.',
  'Compartilhamento indisponível. Abra este caminho UNC no Windows e configure o Gerenciador de Credenciais do Windows; depois tente novamente.':
      'Share unavailable. Open this UNC path in Windows and configure Windows Credential Manager, then retry.',
  'Reconecte este servidor.': 'Reconnect this server.',
  'Desative o modo offline para sincronizar fontes.':
      'Turn off offline mode to sync sources.',
  'Reconecte esta fonte antes de sincronizar.':
      'Reconnect this source before syncing.',
  'Cancele a sincronização e aguarde antes de remover esta fonte.':
      'Cancel sync and wait before removing this source.',
  'A origem da mídia não corresponde à fonte.': 'Media origin mismatch.',
  'Caminho de arquivo WebDAV inválido.': 'Invalid WebDAV file path.',
  'Caminho de compartilhamento inválido.': 'Invalid share path.',
  'Sincronize esta fonte novamente.': 'Sync this source again.',
  'Esta fonte não está disponível no modo offline.':
      'This source is unavailable in offline mode.',
  'Reconecte a fonte original desta faixa.':
      'Reconnect the original source for this track.',
  'A sessão da fonte mudou. Tente novamente.':
      'The source session changed. Retry.',
  'Fonte desconectada.': 'Source disconnected.',
  'Reconecte o Google Drive.': 'Reconnect Google Drive.',
  'O login do Google expirou ou foi rejeitado. Confira o registro OAuth para desktop e reconecte.':
      'Google login expired or was rejected. Check the desktop OAuth registration and reconnect.',
  'O Google não retornou acesso offline. Autorize novamente.':
      'Google did not return offline access. Authorize again.',
  'Não foi possível abrir o navegador do sistema.':
      'Could not open the system browser.',
  'A autorização do Google foi recusada.':
      'Google authorization was declined.',
  'Informe um Client ID OAuth do Google para desktop.':
      'Enter a Google OAuth desktop client ID.',
  'Reconecte este servidor de mídia.': 'Reconnect this media server.',
  'Não foi possível salvar a configuração da fonte.':
      'Could not save the source settings.',
  'Acesso negado. Reconecte esta fonte ou confira suas permissões.':
      'Access denied. Reconnect this source or check its permissions.',
  'Cancelado. Catálogo existente preservado.':
      'Canceled. Existing catalog preserved.',
  'Conectando…': 'Connecting…',
  'Fonte indisponível. Confira o endereço, as permissões da conta e a conexão e tente novamente.':
      'Source unavailable. Check the address, account permissions and connection, then retry.',
  'Pronto. Sincronize para verificar a conexão e atualizar o catálogo.':
      'Ready. Sync to check this connection and update the catalog.',
  'Desconectado. Reconecte para restaurar o acesso à biblioteca e às playlists.':
      'Disconnected. Reconnect to restore access to your library and playlists.',
  'Não foi possível conectar. Confira endereço, credenciais e registro do provedor e tente novamente.':
      'Could not connect. Check the address, credentials and provider registration, then retry.',
  'Deixe vazio para incluir a biblioteca de áudio acessível a este usuário.':
      'Leave empty to include the audio library accessible to this user.',
  'Consulta título, artista, álbum e duração quando suas letras não estão disponíveis. Desativado no modo offline.':
      'Looks up the track title, artist, album and duration when your own lyrics are unavailable. Disabled in offline mode.',
  'Buscar uma breve biografia do artista no TheAudioDB. Descrições em cache ficam disponíveis offline.':
      'Fetch a short artist biography from TheAudioDB. Cached descriptions are available offline.',
  'Client ID OAuth para desktop': 'Desktop OAuth client ID',
  'Abrindo o Music Time': 'Opening Music Time',
  'Não foi possível iniciar o Music Time': 'Could not start Music Time',
  'Mostrar biblioteca': 'Show library',
  'Ocultar biblioteca': 'Hide library',
  'Salvar conexão': 'Save connection',
  'Nome da fonte': 'Source name',
  'Usuário do servidor':
      'Username',
  'Senha do servidor':
      'Password',
  'Segredo do cliente para desktop (se o Google pedir)':
      'Desktop client secret (if required by Google)',
  'ID da pasta de música (opcional)':
      'Music folder ID (optional)',
  'Deixe vazio para usar o Meu Drive. O ID é a parte final do endereço da pasta no Google Drive. As subpastas entram também.':
      'Leave empty for My Drive. A folder ID is the final part of its Google Drive URL. Subfolders are included.',
  'Caminho UNC da pasta de música':
      'UNC music folder',
  'Endereço do servidor ou da pasta de música':
      'Server / music folder URL',
  'Exemplo: \\\\servidor\\pasta\\Músicas. Para o acesso, use o Gerenciador de Credenciais do Windows.':
      'Example: \\\\server\\share\\Music. Use Windows Credential Manager for authentication.',
  'Informe o endereço completo da pasta de música no WebDAV, com o caminho do servidor, se houver.':
      'Enter the full WebDAV music folder URL, including any server path.',
  'Inclua o caminho base do servidor, se houver, por exemplo https://server/emby/.':
      'Include the server base path when applicable, for example https://server/emby/.',
  'ID da pasta da biblioteca (opcional)':
      'Library folder ID (optional)',
  'Número da faixa': 'Track number',
  'Disco / faixa': 'Disc / track number',
  'Disco': 'Disc',
  'Disco não informado': 'Disc not specified',
  'Escolha um artista': 'Choose an artist',
  'Escolha um período': 'Choose a period',
  'Cache de letras': 'Lyrics cache',
  'Biografias de artistas': 'Artist biographies',
  'Tamanho dos downloads': 'Download size',
  'Tamanho do cache': 'Cache size',
  'Faixas em cache': 'Cached tracks',
  'Downloads disponíveis': 'Available downloads',
  'Downloads permanentes': 'Permanent downloads',
  'Duração total': 'Total duration',
  'Faixas na biblioteca': 'Tracks in the library',
  'Integrações': 'Integrations',
  'Personalização': 'Customization',
  'Geral': 'General',
  'Origem': 'Origin',
  'Arquivo local': 'Local file',
  'Começar novamente e reiniciar': 'Start again and restart',
  'Fonte indisponível. Verifique o status e tente novamente.':
      'Source unavailable. Check its status and retry.',
  'Registre um aplicativo OAuth para desktop no Google Cloud, ative a API Drive e permita sua conta na tela de consentimento. O Music Time solicita acesso somente para leitura pelo navegador.':
      'Register an OAuth desktop application in Google Cloud, enable the Drive API and allow your account on the consent screen. Music Time requests read-only access through your browser.',
  'Atualizar resumo': 'Refresh summary',
  'Nenhum artista similar encontrado na sua biblioteca.':
      'No similar artists found in your library.',
  'Mais deste artista': 'More by this artist',
  'Entendo que os dados do app, os acessos e os downloads serão apagados. As músicas originais não serão apagadas.':
      'I understand that app data, sign-ins and downloads will be deleted. Original music will not be deleted.',
  'HTTP envia credenciais e áudio sem criptografia. Use apenas em uma rede confiável.':
      'HTTP sends credentials and audio without encryption. Use only on a trusted network.',
  'Desconectar esta fonte?': 'Disconnect this source?',
  'O acesso é apagado e as faixas ficam ocultas. Ao reconectar, elas e as playlists voltam como estavam.':
      'Access is removed and the tracks are hidden. When you reconnect, they and the playlists come back as they were.',
  'As credenciais ficam no cofre do sistema e não entram no backup. A sincronização lê a fonte sem modificar suas músicas.':
      'Credentials are stored in the system vault and excluded from backups. Sync reads the source without modifying your music files.',
  'Não foi possível calcular o resumo da coleção.':
      'Could not calculate collection summary.',
  'Veja se outra janela do Music Time ainda está fechando e se há espaço no disco. Suas músicas originais não são alteradas.':
      'Check whether another Music Time window is still closing and that there is disk space. Your original music is not changed.',
  'Permitir HTTP para este servidor': 'Allow HTTP for this server',
  'Lista': 'List',
  'Cards pequenos': 'Small cards',
  '5 linhas': '5 lines',
  '3 linhas': '3 lines',
  'Cards': 'Cards',
  'Detalhada': 'Detailed',
  'Cards compactos': 'Compact cards',
  'Grade de cards compacta': 'Compact card grid',
  'Grade de cards': 'Card grid',
  'faixas disponíveis': 'available tracks',
  'Tipo de visualização': 'View type',
  'Digite a palavra de confirmação': 'Type the confirmation word',
  'Inicie uma faixa para continuar ouvindo aqui.':
      'Start a track to keep listening here.',
  'Selecionar': 'Select',
  'Favoritar playlist': 'Favorite playlist',
  'Remover playlist dos favoritos': 'Remove playlist favorite',
  'Abrir playlist': 'Open playlist',
  'Ainda não há itens disponíveis nesta seção.':
      'No items available for this section yet.',
  'Nenhum arquivo': 'No files',
  'Reproduções globais': 'Global plays',
  'Revisão final · 3 de 3': 'Final review · 3 of 3',
  'Marque playlists como favoritas para vê-las aqui.':
      'Mark playlists as favorites to see them here.',
  'Ouvintes na comunidade': 'Community listeners',
  'Reproduções do álbum na comunidade': 'Community album plays',
  'Apaga os dados do Music Time e desconecta as contas. Suas músicas originais não são apagadas. Pede três confirmações.':
      'Deletes Music Time data and disconnects accounts. Your original music is not deleted. Asks for confirmation three times.',
  'Biografia · TheAudioDB': 'Biography · TheAudioDB',
  'Cache automático': 'Automatic cache',
  'Ativar disponíveis offline': 'Activate Available Offline',
  'Ouvindo agora': 'Now listening',
  'Artistas mais ouvidos': 'Most played artists',
  'Álbuns adicionados recentemente': 'Recently added albums',
  'Artistas adicionados recentemente': 'Recently added artists',
  'Descobrir artistas': 'Discover artists',
  'Descobrir álbuns': 'Discover albums',
  'Artistas favoritos': 'Favorite artists',
  'Faixas favoritas': 'Favorite songs',
  'Playlists favoritas': 'Favorite playlists',
  'Informações': 'Information',
  'Fontes locais': 'Local sources',
  'Sessão Last.fm salva no cofre':
      'Last.fm session stored in the system vault',
  'Last.fm desconectado': 'Last.fm disconnected',
  'Preparando o Music Time…': 'Preparing Music Time…',
  'Preparando o motor de áudio…': 'Preparing the audio engine…',
  'Carregando preferências…': 'Loading preferences…',
  'Abrindo sua biblioteca…': 'Opening your library…',
  'Abrindo o banco da biblioteca…': 'Opening the library database…',
  'OneDrive conectado': 'OneDrive connected',
  'OneDrive desconectado': 'OneDrive disconnected',
  'Aguardando autorização no navegador…':
      'Waiting for authorization in your browser…',
  'Nenhuma pasta selecionada': 'No folder selected',
  'Raiz do OneDrive (todas as pastas)': 'OneDrive root (all folders)',
  'Raiz do OneDrive': 'OneDrive root',
  'Registro Microsoft de aplicativo desktop. Não use senha ou segredo.':
      'Microsoft desktop app registration. Do not enter a password or client secret.',
  'Salvo no cofre do sistema': 'Stored in the system credential vault',
  'API key Last.fm': 'Last.fm API key',
  'API secret Last.fm': 'Last.fm API secret',
  'Animações da reprodução': 'Playback animations',
  'Preserva edições/identificadores diferentes e os arquivos originais. Requer numeração e duração conhecidas.':
      'Preserves different editions, identifiers and original files. Requires known track numbers and durations.',
  'Escolha uma música': 'Choose a track',
  'Sua coleção aparece na Biblioteca':
      'Your collection appears in Library',
  '0 músicas': '0 tracks',
  'Não foi possível atualizar a biblioteca. Tente novamente.':
      'Could not refresh the library. Try again.',
  'Disponível': 'Available',
  'Indisponível': 'Unavailable',
  'Gênero': 'Genre',
  'Ano de lançamento': 'Release year',
  'Não ouvidas': 'Unplayed',
  'Álbuns favoritos': 'Favorite albums',
  'Sessão atual': 'Current session',
  'A sessão mudou durante o login. Tente novamente.':
      'The session changed during sign-in. Try again.',
  'O login não identificou um OneDrive válido.':
      'Sign-in did not identify a valid OneDrive.',
  'A sessão Microsoft salva está inválida. Reconecte pelo navegador.':
      'The saved Microsoft session is invalid. Reconnect in your browser.',
  'A sessão Microsoft mudou durante a operação. Tente novamente.':
      'The Microsoft session changed during this action. Try again.',
  'O OneDrive retornado não corresponde à sessão salva. Reconecte a conta pelo navegador.':
      'This OneDrive does not match the saved session. Reconnect the account in your browser.',
  'O login Microsoft não está configurado corretamente nesta instalação do Music Time.':
      'Microsoft sign-in is not configured correctly in this installation.',
  'O registro Microsoft não permite este login. Confira o Client ID, o suporte a contas pessoais e habilite fluxos de cliente público em Autenticação.':
      'The Microsoft app registration does not allow this sign-in. Check the client ID, personal account support and public client flows under Authentication.',
  'O registro Microsoft precisa da permissão delegada Files.Read do Microsoft Graph.':
      'The Microsoft registration needs the delegated Microsoft Graph Files.Read permission.',
  'A autorização foi recusada. Inicie novamente e permita a leitura dos seus arquivos.':
      'Authorization was declined. Start again and allow read access to your files.',
  'O código expirou. Clique em Conectar para gerar outro.':
      'The code expired. Click Connect to generate another.',
  'O código não é mais válido. Inicie uma nova conexão.':
      'The code is no longer valid. Start a new connection.',
  'A sessão expirou ou foi revogada. Conecte novamente a conta.':
      'The session expired or was revoked. Reconnect the account.',
  'A Microsoft exige uma nova autorização. Conecte novamente pelo navegador.':
      'Microsoft requires new authorization. Reconnect in your browser.',
  'A Microsoft está temporariamente indisponível. Tente novamente mais tarde.':
      'Microsoft is temporarily unavailable. Try again later.',
  'A Microsoft não concluiu o login. Confira o registro do aplicativo e tente novamente.':
      'Microsoft did not complete sign-in. Check the app registration and try again.',
  'O retorno do navegador não corresponde ao registro. Registre http://localhost:42813/oauth em Aplicativos móveis e desktop.':
      'The browser callback does not match the registration. Register http://localhost:42813/oauth under Mobile and desktop applications.',
  'O registro do Music Time não foi encontrado. Confira a configuração do aplicativo.':
      'The Music Time app registration was not found. Check the app configuration.',
  'Este registro não aceita a conta escolhida. Use uma conta Microsoft pessoal e um registro que aceite contas pessoais.':
      'This registration does not accept the selected account. Use a personal Microsoft account and a registration supporting personal accounts.',
  'Uma política da organização bloqueou o acesso. Use a conta pessoal ou consulte o administrador.':
      'An organization policy blocked access. Use your personal account or contact the administrator.',
  'O registro exige segredo de cliente. Configure o Music Time como aplicativo público/nativo.':
      'The registration requires a client secret. Configure Music Time as a public/native application.',
  'A Microsoft retornou uma resposta inválida. Tente novamente.':
      'Microsoft returned an invalid response. Try again.',
  'A Microsoft não retornou um código válido. Tente novamente.':
      'Microsoft did not return a valid code. Try again.',
  'Não foi possível receber o retorno do navegador. A porta local pode estar em uso. Feche outras tentativas de conexão e tente novamente pelo navegador.':
      'Could not receive the browser callback. The local port may be in use. Close other sign-in attempts and try again.',
  'Não foi possível abrir o navegador. Feche outras tentativas de conexão e tente novamente pelo navegador.':
      'Could not open the browser. Close other sign-in attempts and try again.',
  'O login demorou demais. Feche outras tentativas de conexão e tente novamente pelo navegador.':
      'Sign-in timed out. Close other sign-in attempts and try again in your browser.',
  'Microsoft não retornou uma sessão válida.':
      'Microsoft did not return a valid session.',
  'A sessão Microsoft mudou. A renovação anterior foi descartada; tente novamente.':
      'The Microsoft session changed. The earlier refresh was discarded; try again.',
  'Conecte o OneDrive pelo navegador em Configurações → Fontes.':
      'Connect OneDrive in your browser through Settings → Sources.',
  'A conta Microsoft mudou durante a operação. Tente novamente.':
      'The Microsoft account changed during this action. Try again.',
  'O endereço do arquivo musical não é válido. Tente novamente.':
      'The music file address is invalid. Try again.',
  'O servidor não aceitou a leitura parcial. O teste foi interrompido para evitar baixar o arquivo inteiro; a reprodução ainda pode funcionar.':
      'The server did not accept partial reading. The check stopped to avoid downloading the entire file; playback may still work.',
  'A leitura parcial retornou uma resposta inválida. Tente novamente.':
      'Partial reading returned an invalid response. Try again.',
  'O arquivo musical não retornou a amostra esperada. Tente novamente.':
      'The music file did not return the expected sample. Try again.',
  'O endereço do arquivo musical não pôde ser acessado. Tente novamente.':
      'The music file address could not be accessed. Try again.',
  'O OneDrive retornou uma identificação inválida. Tente novamente.':
      'OneDrive returned an invalid identifier. Try again.',
  'O OneDrive negou a leitura. Confira o consentimento Files.Read e as permissões da pasta.':
      'OneDrive denied read access. Check Files.Read consent and folder permissions.',
  'Esta conta não possui um OneDrive disponível. Abra o OneDrive no navegador para configurar o drive.':
      'This account has no available OneDrive. Open OneDrive in your browser to set it up.',
  'A pasta ou arquivo não foi encontrado. Escolha novamente a pasta musical.':
      'The folder or file was not found. Select your music folder again.',
  'O OneDrive não respondeu corretamente. Tente novamente mais tarde.':
      'OneDrive did not respond correctly. Try again later.',
  'Chave Last.fm inválida ou suspensa. Consulte suas chaves no site e atualize a configuração.':
      'The Last.fm API key is invalid or suspended. Check your keys on the website and update the configuration.',
  'Perfil Last.fm não encontrado. Confira o nome de usuário.':
      'Last.fm profile not found. Check the username.',
  'Sessão Last.fm expirada. Autorize novamente pelo navegador.':
      'The Last.fm session expired. Authorize again in your browser.',
  'Sem conexão. Confira a internet e tente novamente.':
      'No connection. Check your internet connection and try again.',
  'Falha de conexão. Confira a internet e tente novamente.':
      'Connection failed. Check your internet connection and try again.',
  'A conexão demorou demais. Tente novamente.':
      'The connection timed out. Try again.',
  'Não foi possível terminar. Confira os dados e a internet e tente novamente.':
      'Could not finish. Check the details and the internet, then try again.',
  'Não foi possível salvar o Client ID. Tente novamente.':
      'Could not save the client ID. Try again.',
  'Outra conta está fazendo login. Conclua ou cancele antes de iniciar novamente.':
      'Another account is signing in. Finish or cancel it before trying again.',
  'A conta não retornou um OneDrive válido.':
      'The account did not return a valid OneDrive.',
  'Sessão Microsoft e OneDrive: acesso confirmado.':
      'Microsoft session and OneDrive: access confirmed.',
  'Escolha a pasta musical para verificar a leitura de músicas.':
      'Select your music folder to check read access.',
  'A seleção não corresponde a uma pasta. Escolha novamente a pasta musical.':
      'The selection is not a folder. Select your music folder again.',
  'A pasta não pertence ao OneDrive desta sessão. Escolha novamente a pasta musical.':
      'The folder does not belong to this session’s OneDrive. Select your music folder again.',
  'Nenhuma música indexada nesta pasta. Sincronize e repita a verificação.':
      'No tracks are indexed in this folder. Sync it and repeat the check.',
  'Agora teste reproduzir e avançar na música. Repita após fechar e abrir o aplicativo.':
      'Now test playback and seeking. Repeat after closing and reopening the app.',
  'A faixa atual não foi enviada. Confira a conexão com o Last.fm.':
      'The current track was not sent. Check your Last.fm connection.',
  'Não foi possível guardar a reprodução para envio.':
      'Could not save the play for sending.',
  'O serviço está fora do ar por enquanto.':
      'Service temporarily unavailable.',
  'O serviço não confirmou. O envio não será repetido.':
      'The service did not confirm. It will not be sent again.',
  'A fila do Last.fm não foi enviada. Confira a internet e a conexão da conta.':
      'The Last.fm queue was not sent. Check the internet and the account connection.',
  'A conta desta música não está conectada. Reconecte a fonte correspondente; downloads locais continuam disponíveis.':
      'This track’s account is not connected. Reconnect its source; local downloads remain available.',
  'Esta música pertence a outra conta OneDrive. Conecte a conta correspondente para reproduzi-la; os downloads locais continuam disponíveis.':
      'This track belongs to another OneDrive account. Connect that account to play it; local downloads remain available.',
  'Download não concluído. Confira rede e espaço disponível.':
      'Download incomplete. Check the network and available disk space.',
  'Esta faixa não está disponível offline. Desative o modo offline para acessar a nuvem.':
      'This track is not available offline. Turn off offline mode to access its source.',
  'O modo offline está ativo. Escolha uma faixa disponível neste dispositivo.':
      'Offline mode is on. Choose a track available on this device.',
  'Não foi possível reproduzir este arquivo.':
      'Could not play this file.',
  'Formato ou versão de backup incompatível.':
      'Incompatible backup format or version.',
  'Não foi possível salvar preferências.': 'Could not save preferences.',
  'Backup restaurado. Reconecte fontes quando necessário; a reprodução permanece pausada.':
      'Backup restored. Reconnect sources if needed; playback remains paused.',
  'O Music Time voltou ao início. Adicione suas fontes para começar.':
      'Music Time was erased. Add your sources to start.',
  'Preparando leitura rápida de metadados sem capas…':
      'Preparing a fast metadata read without covers…',
  'Use uma imagem PNG ou JPEG de até 4 MB.':
      'Use a PNG or JPEG image up to 4 MB.',
  'Ordenação deve conter todas as ocorrências da playlist.':
      'The order must contain every playlist occurrence.',
  'Aguardando inicialização': 'Waiting for startup',
  'Informe seu usuário do Last.fm para atualizar os dados.':
      'Enter your Last.fm username to update the data.',
  'Atualização automática desativada': 'Automatic refresh is off',
  'Atualização agendada após a inicialização':
      'Refresh scheduled after startup',
  'Atualização adiada: modo offline ativo':
      'Refresh postponed: offline mode is on',
  'Modo offline ativo: usando os dados salvos.':
      'Offline mode is on: using saved data.',
  'Informe seu usuário Last.fm.': 'Enter your Last.fm username.',
  'Atualizando os dados do Last.fm…': 'Updating Last.fm data…',
  'Dados do Last.fm atualizados': 'Last.fm data updated',
  'Não foi possível atualizar os dados do Last.fm. Confira usuário, chave e internet. Os dados anteriores continuam.':
      'Could not update Last.fm data. Check the username, key and internet. The previous data stays.',
  'favoritos': 'loved tracks',
  'recentes': 'recent plays',
  'mais ouvidas': 'top tracks',
  'último mês': 'last month',
  'reproduções': 'plays',
  'faixas': 'tracks',
  'às': 'at',
  'Não informado': 'Not provided',
  'faixas aguardando cache': 'tracks waiting for caching',
  'arquivos disponíveis. Não expiram automaticamente.':
      'files available. They do not expire automatically.',
  'arquivos completos. Removidos após 30 dias sem uso ou ao atingir o limite.':
      'complete files. Removed after 30 days without use or when the size limit is reached.',
  'arquivos': 'files',
  'Downloads ativos': 'Active downloads',
  'Arquivos baixados · permanentes': 'Downloaded files · permanent',
  'Grade': 'Grid',
  'Tamanho dos mixes': 'Mix size',
  'Criar e reproduzir mix': 'Create and play mix',
  'Tentar novamente': 'Retry',
  'Use um número de 1 a 9999': 'Enter a whole number from 1 to 9999',
  'Repetir': 'Repeat',
  'Fila': 'Queue',
  'Nome': 'Name',
  'Importar': 'Import',
  'Zerar ajuste': 'Reset offset',
  'Data indisponível': 'Date unavailable',
  'Não foi possível abrir este arquivo.': 'Could not open this file.',
  'Não foi possível carregar esta página. Tente novamente.':
      'Could not load this page. Try again.',
  'Não foi possível preparar esta visualização. Tente novamente.':
      'Could not prepare this view. Try again.',
  'Não foi possível preparar o início. Tente novamente.':
      'Could not prepare Home. Try again.',
  'Não foi possível calcular o armazenamento. Tente novamente.':
      'Could not calculate storage usage. Try again.',
  'Não foi possível concluir a limpeza. Tente novamente.':
      'Could not finish cleanup. Try again.',
  'Escolher arquivo': 'Choose file',
  'Usar link HTTPS': 'Use HTTPS link',
  'Remover imagem personalizada': 'Remove custom image',
  'Link da imagem': 'Image URL',
  'Usar imagem': 'Use image',
  'Verificar arquivos offline': 'Verify offline files',
  'Pausar download': 'Pause download',
  'Remover do cache': 'Remove from cache',
  'Regenerar mixes': 'Regenerate mixes',
  'Nenhuma faixa correspondente no ranking retornado.':
      'No matching tracks in the returned chart.',
  'Restaurar tags originais': 'Restore original tags',
  'Mesclar': 'Merge',
  'Alternar tela cheia': 'Toggle full screen',
  'Nome da playlist': 'Playlist name',
  'Minimizar': 'Minimize',
  'Maximizar/restaurar': 'Maximize / restore',
  'Informe um título': 'Enter a title',
  'Informe um número inteiro válido': 'Enter a valid whole number',
  'Consultar seu perfil': 'Look up your profile',
  'faixas da biblioteca': 'library tracks',
  'desligado': 'off',
  'fila': 'queue',
  'faixa': 'track',
  'Não foi possível ler a sessão Last.fm no cofre':
      'Could not read the Last.fm session from the vault',
  'Last.fm não conectado': 'Last.fm is not connected',
  'Filtros': 'Filters',
  'Fonte': 'Source',
  'Conta': 'Account',
  'Pasta (inclui subpastas)': 'Folder (including subfolders)',
  'Pré-carregamento automático': 'Automatic preloading',
  'Cache automático · 30 dias': 'Automatic cache · 30 days',
  'Remover seleção offline': 'Remove offline selection',
  'As mudanças aparecem na hora.': 'Changes show right away.',
  'Não foi possível criar o mix. Confira os filtros e a configuração Last.fm.':
      'Could not create the mix. Check the filters and Last.fm setup.',
  'Ações da seleção': 'Selection actions',
  'Dados Last.fm indisponíveis. Confira a chave e a conexão.':
      'Last.fm data is unavailable. Check the API key and connection.',
  'Ocultar da biblioteca': 'Hide from library',
  'Reexibir na biblioteca': 'Show in library',
  'Visibilidade na biblioteca': 'Library visibility',
  'Itens visíveis': 'Visible items',
  'Incluir itens ocultos': 'Include hidden items',
  'Somente itens ocultos': 'Hidden items only',
  'Caminho do arquivo na fonte': 'File path in source',
  'Editar informações': 'Edit information',
  'Filtros da página': 'Page filters',
  'Ações da fonte': 'Source actions',
  'Editar informações no Music Time': 'Edit information in Music Time',
  'Salvar no app': 'Save in the app',
  'Escolha com qual juntar. A mudança vale só no app: os arquivos não são alterados.':
      'Choose what to merge with. It only changes the app: your files stay as they are.',
  'Nenhuma playlist corresponde à busca.':
      'No playlists match your search.',
  'Client ID do seu aplicativo': 'Client ID of your application',
  'Importe favoritos e até 200 reproduções recentes usando a chave da API e seu nome de usuário. Não exige conexão para scrobbling; perfis privados podem restringir a consulta.':
      'Import loved tracks and up to 200 recent plays using your API key and username. Scrobbling authorization is not required; private profiles may restrict access.',
  'Usuário Last.fm': 'Last.fm username',
  'Favoritos, recentes e rankings ficam disponíveis para consulta. A importação para favoritos e playlists continua separada.':
      'Loved tracks, recent plays and charts can be viewed. Importing favorites and playlists is a separate action.',
  'Não foi possível atualizar a fonte.': 'Could not update this source.',
  'Veja se outra janela do Music Time ainda está fechando e se há espaço no disco. Suas músicas não são alteradas.':
      'Check whether another Music Time window is still closing and that there is disk space. Your music is not changed.',
  'O tamanho das capas já está no banco da biblioteca. Para apagar downloads, use Biblioteca → Downloads. Suas músicas originais nunca são apagadas.':
      'The size of the covers is part of the library database. To delete downloads, use Library → Downloads. Your original music is never deleted.',
  'Os downloads permanentes, as músicas originais e a faixa que está tocando não são apagados.':
      'Permanent downloads, original music and the track playing are not deleted.',
  'Mixes por década': 'Decade mixes',
  'Mixes por artista': 'Artist mix',
  'Mixes por gênero': 'Genre mixes',
  'Last.fm · Mais ouvidas': 'Last.fm · Top tracks',
  'Last.fm · Último mês': 'Last.fm · Last month',
  'Mix de favoritos': 'Favorites mix',
  'Descobertas da biblioteca': 'Library discoveries',
  'Redescobertas': 'Rediscoveries',
  'Mix offline': 'Offline mix',
  'Mix pessoal': 'Personal mix',
  'Ajuste': 'Offset',
  'Artistas similares · Last.fm': 'Similar artists · Last.fm',
  'Popularidade do álbum · Last.fm': 'Album popularity · Last.fm',
  'Suas mais ouvidas': 'Your top tracks',
  'Suas mais ouvidas · Último mês': 'Your top tracks · Last month',
  'Popularidade do álbum': 'Album popularity',
  'Artistas relacionados': 'Related artists',
  'Buscando o ranking…': 'Loading the chart…',
  'Ranking online, completado com as suas reproduções.':
      'Online chart, completed with your plays.',
  'O serviço de recomendações não respondeu. Usando os dados salvos ou a sua biblioteca.':
      'The recommendation service did not respond. Using saved data or your library.',
  'O serviço não trouxe recomendações. Usando sua biblioteca.':
      'The service returned no recommendations. Using your library.',
  'Nenhum artista parecido com faixas na sua biblioteca. Confira as Integrações ou use o Mix de artista.':
      'No similar artist with tracks in your library. Check Integrations or use Artist mix.',
  'Atualizar recomendações': 'Refresh recommendations',
  'Priorizar dados de': 'Prioritize data from',
  'só dados salvos': 'saved data only',
  'Vale para rankings, mixes, semelhantes e card do álbum. Se faltar um dado, o outro serviço é usado. Os envios não mudam.':
      'Applies to rankings, mixes, similar artists and the album card. When data is missing, the other service is used. Submissions are not affected.',
  'Juntar o que tocou em outros players':
      'Include what other players played',
  'O que outros players registraram no ListenBrainz ou no Last.fm entra no histórico, nas contagens e no Descobrir. O que tocou aqui e também foi enviado conta uma vez.':
      'What other players registered in ListenBrainz or Last.fm joins the history, the counts and Discover. What played here and was also sent counts once.',
  'Consultar recomendações do ListenBrainz':
      'Use ListenBrainz recommendations',
  'Rankings, artistas semelhantes, álbuns, tags e seus mais ouvidos. Envia nomes de artistas ao MusicBrainz e ao ListenBrainz. Requer a conta conectada.':
      'Rankings, similar artists, albums, tags and your top tracks. Sends artist names to MusicBrainz and ListenBrainz. Requires a connected account.',
  'Usar recomendações do ListenBrainz':
      'Use ListenBrainz recommendations',
  'Enviar novos favoritos ao ListenBrainz':
      'Send new favorites to ListenBrainz',
  'Ao favoritar uma faixa no app, marcar também no ListenBrainz. Desfavoritar no app não remove o favorito no serviço.':
      'Favoriting a track in the app also loves it on ListenBrainz. Unfavoriting in the app does not remove it there.',
  'Importar favoritos do ListenBrainz': 'Import ListenBrainz favorites',
  'Importar favoritos do ListenBrainz?': 'Import ListenBrainz favorites?',
  'Nenhum favorito retornado pelo ListenBrainz':
      'No favorites returned by ListenBrainz',
  'Não foi possível criar o mix. Confira os filtros.':
      'Could not create the mix. Check the filters.',
  'Não há dados para este mix. Ouça músicas ou confira as integrações.':
      'No data for this mix. Play some music or check the integrations.',
  'Envio de favoritos adiado.': 'Sending favorites postponed.',
  'Favoritos enviados ao ListenBrainz.':
      'Favorites sent to ListenBrainz.',
  'Fila de favoritos indisponível. Tente novamente.':
      'Favorites queue unavailable. Try again.',
  'Reconecte o ListenBrainz.': 'Reconnect ListenBrainz.',
  'Uma faixa favorita não foi identificada no ListenBrainz.':
      'A favorite track could not be identified on ListenBrainz.',
  'O cache sai sozinho após 30 dias sem uso ou quando chega ao limite. Os downloads ficam até você remover.':
      'The cache clears itself after 30 days without use or at the limit. Downloads stay until you remove them.',
  'Remove biblioteca, fontes, playlists, favoritos, histórico, fila, preferências, sessões e downloads gerenciados pelo app. As músicas originais no computador e nas nuvens são preservadas. Uma cópia do catálogo, sem senhas nem sessões, fica na pasta backups do app: apague-a também se não quiser guardar nada. A chave da API Last.fm e os dados salvos do Last.fm também são apagados: criar outra chave exige Pro, e na conta grátis eles não podem ser baixados de novo. Exporte-os antes em Integrações. O app será reiniciado.':
      'Remove the library, sources, playlists, favorites, history, queue, preferences, sessions and app-managed downloads. Original music on your computer and in the cloud is preserved. A copy of the catalog, without passwords or sessions, stays in the backups folder of the app: delete it too if you want to keep nothing. The Last.fm API key and saved Last.fm data are removed too: a new key requires Pro, and a free account cannot download the data again. Export it first under Integrations. The app will restart.',
  'RESETAR': 'RESET',
  'RESTAURAR': 'RESTORE',
  'Selecione uma faixa para ver a letra.':
      'Select a track to see its lyrics.',
  'Adiantar letra em 250 ms': 'Move lyrics forward by 250 ms',
  'Atrasar letra em 250 ms': 'Delay lyrics by 250 ms',
  'Letra sem sincronização': 'Unsynchronized lyrics',
  'Voltar à letra atual': 'Back to the current lyric',
  'Personalizar imagem do artista': 'Customize artist image',
  'Imagem do artista': 'Artist image',
  'Ir para artista': 'Go to artist',
  'Ir para álbum': 'Go to album',
  'Pausados ou com falha': 'Paused or failed',
  'Selecionar faixas': 'Select tracks',
  'Seleções de downloads explícitos': 'Explicit download selections',
  'Limpar cache de áudio': 'Clear audio cache',
  'Limpar cache de áudio?': 'Clear audio cache?',
  'Remover arquivos gerenciados?': 'Remove managed files?',
  'Apagar todos os dados do Music Time?': 'Erase all Music Time data?',
  'Restaurar backup?': 'Restore backup?',
  'Mesclar na biblioteca?': 'Merge in the library?',
  'Pesquisar destino': 'Search destination',
  'Carregando músicas…': 'Loading tracks…',
  'Adicione uma fonte para começar sua biblioteca.':
      'Add a source to start your library.',
  'Nenhum resultado. Ajuste a busca e os filtros.':
      'No results. Adjust your search and filters.',
  'Mostrar bibliotecas por fonte': 'Show libraries by source',
  'Selecionar esta pasta': 'Select this folder',
  'Selecionar todas as pastas': 'Select all folders',
  'Gêneros · nenhum selecionado usa todos':
      'Genres · no selection includes all',
  'Deixe vazio para manter a chave salva':
      'Leave empty to keep the saved key',
  'Faixas presentes neste álbum entre as mais ouvidas do artista':
      'Tracks on this album among the artist’s most popular',
  'Reproduções de todos os ouvintes do serviço, não as suas.':
      'Plays by everyone on the service, not yours.',
  'Exibe e reproduz somente músicas locais acessíveis, downloads completos e cache válido.':
      'Show and play only accessible local music, completed downloads and valid cache.',
  'Ocultar afeta a visualização; não remove fontes, arquivos, playlists ou downloads.':
      'Hiding changes visibility; it does not remove sources, files, playlists or downloads.',
  'Normaliza somente caixa e espaços. Não divide nomes por vírgula, ponto ou &. Use mesclar para correções explícitas.':
      'Normalize only letter case and spaces. Names are not split on commas, periods or &. Use merge for explicit corrections.',
  'Não foi possível usar esta imagem. Use PNG, JPEG ou WebP de até 5 MB e link HTTPS acessível.':
      'Could not use this image. Choose PNG, JPEG or WebP up to 5 MB, or an accessible HTTPS link.',
  'Ao terminar a fila, acrescenta faixas do mesmo gênero da sua biblioteca, sem reproduzir músicas externas.':
      'When the queue ends, add tracks of the same genre from your library.',
  'Vale só no app; o arquivo não muda. Separe artistas com ; , : & feat. ou ft. e gêneros com ;. A barra / faz parte do nome.':
      'It only changes the app, not the file. Separate artists with ; , : & feat. or ft. and genres with ;. A slash / is part of the name.',
  'Organizar barra de reprodução': 'Organize playback bar',
  'Organizar menu': 'Organize menu',
  'As seções, a ordem e o jeito de mostrar cada uma.':
      'The sections, their order and how each one is shown.',
  'Título e informações da faixa': 'Track title and information',
  'Reproduzir / pausar': 'Play / pause',
  'Status dos scrobblers': 'Scrobbler status',
  'Scrobblers: precisa reconectar': 'Scrobblers: sign in again',
  'Scrobblers: modo offline': 'Scrobblers: offline mode',
  'Scrobblers: enviando': 'Scrobblers: sending',
  'Scrobblers: envio desligado': 'Scrobblers: sending is off',
  'Precisa reconectar': 'Sign in again',
  'Envio desligado': 'Sending is off',
  'Só o que está tocando': 'Only what is playing',
  'Enviando': 'Sending',
  'Nada enviado ainda.': 'Nothing sent yet.',
  'Enviar reproduções': 'Send plays',
  'Nenhum serviço conectado.': 'No service connected.',
  'Abrir integrações': 'Open integrations',
  'Todas as opções': 'All options',
  'Tempo decorrido': 'Elapsed time',
  'Duração da faixa': 'Track duration',
  'Mover item': 'Move item',
  'Mover para a esquerda': 'Move left',
  'Mover para a direita': 'Move right',
  'Arrastar para ordenar': 'Drag to reorder',
  'Restaurar barra padrão': 'Restore default bar',
  'Usar cor de destaque do Windows': 'Use Windows accent color',
  'Se a cor do sistema estiver indisponível, será usada a cor manual.':
      'If the system color is unavailable, the manual color is used.',
  'Acompanha as alterações de cor do Windows.':
      'Follows Windows accent color changes.',
  'Comportamento': 'Behavior',
  'Textos': 'Text',
  'Play contínuo': 'Continuous play',
  'Cache e pré-carregamento': 'Cache and preloading',
  'Cache automático de áudio': 'Automatic audio cache',
  'Informações da barra': 'Player bar information',
  'Primeira linha: título. Escolha os campos da segunda linha:':
      'First line: title. Choose the fields for the second line:',
  'Modo offline': 'Offline mode',
  'Agrupamento visual': 'Visual grouping',
  'Agrupar variações de nomes de artistas': 'Group artist name variants',
  'Agrupar cópias de álbuns por tags e faixas':
      'Group album copies by tags and tracks',
  'Disponibilidade': 'Availability',
  'Fontes visíveis': 'Visible sources',
  'Textos e espaçamento das letras': 'Lyrics text and spacing',
  'Visualização e ordenação': 'View and sorting',
  'Ações da playlist': 'Playlist actions',
  'Revisar importação': 'Review import',
  'faixas localizadas': 'matched tracks',
  'referências pendentes': 'unresolved references',
  'Localize as referências não encontradas ou remova-as somente desta importação. Os arquivos originais são preservados.':
      'Match missing references or remove them from this import only. Original files are preserved.',
  'Referência remota não suportada': 'Unsupported remote reference',
  'Removida da importação': 'Removed from import',
  'Referência ambígua': 'Ambiguous reference',
  'Faixa não encontrada': 'Track not found',
  'Localizar faixa': 'Find track',
  'Restaurar referência': 'Restore reference',
  'Remover da importação': 'Remove from import',
  'Importar faixas revisadas': 'Import reviewed tracks',
  'Sugestões pelo nome do arquivo. Pesquise para localizar outras faixas.':
      'Suggestions by filename. Search to find other tracks.',
  'Mostrar esta fonte na biblioteca': 'Show this source in the library',
  'Ocultar não remove músicas, playlists ou downloads.':
      'Hiding does not remove songs, playlists or downloads.',
  'Filtros e visualização': 'Filters and view',
  'músicas na biblioteca': 'songs in the library',
  'músicas': 'songs',
  'Ano não informado': 'Year not provided',

  'Não informada': 'Not provided',
  'Sem álbum': 'Unknown album',
  'Nenhuma faixa selecionada': 'No track selected',
  'Ativar letras': 'Enable lyrics',
  'Desativar letras': 'Disable lyrics',
  'Controles de reprodução': 'Playback controls',
  'Limpar busca': 'Clear search',
  'Buscar músicas, artistas, álbuns e playlists':
      'Search songs, artists, albums and playlists',

  'Clássico': 'Classic',
  'Vinil': 'Vinyl',
  'Cassete': 'Cassette',
  'Recolher sidebar': 'Collapse sidebar',
  'Expandir sidebar': 'Expand sidebar',
  'Favoritar': 'Favorite',
  'Remover favorito': 'Unfavorite',
  'Ações da faixa': 'Track actions',
  'Fechar fila': 'Close queue',
  'Anterior': 'Previous',
  'Próxima': 'Next',
  'Próxima página': 'Next page',
  'Página anterior': 'Previous page',
  'Por página: ': 'Per page: ',
  'Selecionar todas': 'Select all',
  'Limpar seleção': 'Clear selection',
  'Álbuns do artista': 'Artist albums',
  'Colunas da lista detalhada': 'Detailed list columns',
  'Capa e título sempre visíveis.': 'Cover and title are always visible.',
  'Aplicar': 'Apply',
  'Tudo': 'All',
  'Filtros da biblioteca': 'Library filters',
  'Somente favoritos': 'Favorites only',
  'Somente disponíveis offline': 'Available offline only',
  'Aplicar filtros': 'Apply filters',
  'Nenhuma playlist encontrada. Crie ou importe na página Playlists.':
      'No playlists found. Create or import one on the Playlists page.',
  'Nome A–Z': 'Name A–Z',
  'Nome Z–A': 'Name Z–A',
  'Nenhuma coleção encontrada. Adicione músicas em Configurações ou ajuste os filtros.':
      'No collections found. Add music in Settings or adjust the filters.',
  'Confirmação final': 'Final confirmation',
  'Backup e dados': 'Backup and data',
  'Backup versionado do catálogo, capas, playlists, favoritos, histórico, fila e preferências, até 128 MB. Credenciais, músicas e downloads físicos não entram no arquivo.':
      'Versioned backup of the catalog, covers, playlists, favorites, history, queue and preferences, up to 128 MB. Credentials, music files and downloaded files are excluded.',
  'Exportar backup': 'Export backup',
  'Restaurar backup': 'Restore backup',
  'Começar novamente': 'Start again',
  'Limpa os dados do Music Time e desconecta as contas. Músicas originais são preservadas. Duas confirmações são obrigatórias.':
      'Clears Music Time data and disconnects accounts. Original music files are preserved. Two confirmations are required.',
  'Apagar tudo e recomeçar': 'Erase everything and start over',
  'Remover download?': 'Remove download?',
  'Remove esta seleção offline. Arquivos usados por outras seleções e músicas originais são preservados.':
      'Removes this offline selection. Files used by other selections and original music files are preserved.',
  'Selecione músicas ou coleções para disponibilizar offline.':
      'Select songs or collections to make available offline.',
  'Enviar pendentes': 'Send pending',
  'Cinco bandas; redução automática de ganho para compensar reforços.':
      'Five bands; automatic gain reduction to compensate for boosts.',
  'Tentar carregar o histórico novamente': 'Retry loading history',
  'Ouça músicas para preencher o histórico.':
      'Listen to music to build your history.',
  'Personalizar início': 'Customize home',
  'Restaurar padrões': 'Restore defaults',
  'Ver tudo': 'See all',
  'Voltar ao início': 'Back to home',
  'Sua biblioteca reunida em um só lugar': 'Your library in one place',
  'Sua música, em todo lugar': 'Your music, everywhere',
  'Fontes e filtros': 'Sources and filters',
  'Continue ouvindo': 'Keep listening',
  'Escolhas da sua coleção, com artistas variados.':
      'Picks from your collection, with a variety of artists.',
  'Explore sua biblioteca': 'Explore your library',
  'Ouça músicas para preencher o histórico e as seções Mais ouvidos e Ouça novamente.':
      'Listen to music to populate your history, Most played and Listen again.',
  'Backup exportado sem credenciais ou arquivos musicais.':
      'Backup exported without credentials or music files.',
  'Não foi possível adicionar arquivos.': 'Could not add files.',
  'Crie uma playlist na página Playlists.':
      'Create a playlist on the Playlists page.',
  'Não foi possível concluir a ação.': 'Could not complete the action.',
  'Não foi possível salvar favorito.': 'Could not save favorite.',
  'Selecione uma música para iniciar a fila.':
      'Select a song to start the queue.',
  'Limpar fila': 'Clear queue',
  'Adicionar seleção à playlist': 'Add selection to playlist',
  'Criar playlist com a seleção': 'Create playlist from selection',
  'Não foi possível concluir a ação da seleção.':
      'Could not complete the selection action.',
  'Salvar seleção como playlist manual':
      'Save selection as a manual playlist',
  'Criar': 'Create',
  'Remover fonte local?': 'Remove local source?',
  'As faixas desta fonte sairão da biblioteca. Arquivos originais, favoritos e referências em playlists serão preservados.':
      'Tracks from this source will leave the library. Original files, favorites and playlist references are preserved.',
  'Fontes ativas': 'Active sources',
  'Adicione pastas ou grupos de arquivos deste computador.':
      'Add folders or groups of files from this computer.',
  'Cancelar sincronização local': 'Cancel local sync',
  'Sincronizar tags e capas': 'Sync tags and covers',
  'Linhas anteriores': 'Previous lines',
  'Letra da faixa': 'Track lyrics',
  'Próximas linhas': 'Next lines',
  'Adicionar música': 'Add song',
  'Adicione músicas em Configurações primeiro.':
      'Add music in Settings first.',
  'Fonte OneDrive da playlist': 'Playlist OneDrive source',
  'Excluir playlist?': 'Delete playlist?',
  'As músicas e os arquivos originais serão preservados.':
      'Songs and original files are preserved.',
  'Crie sua primeira playlist.': 'Create your first playlist.',
  'Adicione músicas a esta playlist.': 'Add songs to this playlist.',
  'Remover da playlist': 'Remove from playlist',
  'Importar playlist': 'Import playlist',
  'Todas as playlists': 'All playlists',
  'Renomear': 'Rename',
  'Exportar playlist': 'Export playlist',
  'Excluir playlist': 'Delete playlist',
  'Letras locais LRC/TXT e letras embutidas quando legíveis. Ajuste de sincronização por faixa em Tocando agora → Letras. Nenhum serviço externo de letras está conectado.':
      'Local LRC/TXT and readable embedded lyrics. Adjust track timing in Now playing → Lyrics. No external lyrics service is connected.',
  'Selecionar pasta musical': 'Select music folder',
  'Só arquivos de áudio desta pasta e de suas subpastas.':
      'Only audio files from this folder and its subfolders.',
  'Esta pasta não contém subpastas.': 'This folder has no subfolders.',
  'Pasta selecionada': 'Selected folder',
  'Subpasta incluída na seleção': 'Subfolder included in selection',
  'Voltar': 'Back',
  'Ver as faixas': 'Show the tracks',
  'Esconder as faixas': 'Hide the tracks',
  'Ações do que falta': 'Actions for what is left',
  'Adicionar o que falta à fila': 'Add what is left to the queue',
  'Voltar à página anterior': 'Back to the previous page',
  'Andar entre os itens': 'Move between items',
  'Setas': 'Arrows',
  'Abrir o item': 'Open the item',
  'Menu do item': 'Menu of the item',
  'Rolar a página': 'Scroll the page',
  'Começo ou fim da página': 'Start or end of the page',
  'Início, Tocando agora, Descobrir…': 'Home, Now playing, Discover…',
  '1 a 6': '1 to 6',
  'Trocar entre página, player e menu': 'Switch between page, player and menu',
  'Envios Last.fm': 'Last.fm submissions',
  'Nenhum envio registrado.': 'No submissions recorded.',
  'Nome da fonte OneDrive': 'OneDrive source name',
  'Conecte seu OneDrive pessoal': 'Connect your personal OneDrive',
  'Entre na sua conta Microsoft pelo navegador e autorize o acesso às músicas. Depois, escolha a pasta musical. A conexão será concluída automaticamente no Music Time.':
      'Sign in to Microsoft in your browser and authorize access to music. Then choose your music folder. Music Time completes the connection automatically.',
  'Antes de conectar, cole aqui o Client ID do aplicativo que você criou no site da Microsoft.':
      'Before connecting, paste here the Client ID of the application you created on the Microsoft website.',
  'Conectar pelo navegador': 'Connect in browser',
  'Cancelar conexão': 'Cancel connection',
  'Pasta musical': 'Music folder',
  'Escolher pasta': 'Choose folder',
  'Sincronizar músicas': 'Sync music',
  'Verificar conexão, pasta e leitura':
      'Check connection, folder and reading',
  'Desconectar só encerra o acesso a esta conta. A biblioteca e os downloads continuam.':
      'Disconnecting only ends access to this account. The library and downloads stay.',
  'Inclui as subpastas. Lê só as informações e a capa de cada arquivo, sem baixar a música inteira.':
      'Includes subfolders. Reads only the information and cover of each file, without downloading the whole song.',
  'Cancelar sincronização': 'Cancel sync',
  'A sincronização parou por um erro. Tente novamente. Abaixo está o resumo da última que terminou.':
      'The sync stopped because of an error. Try again. Below is the summary of the last one that finished.',
  'Sincronização cancelada. Parte das faixas pode ter entrado; sincronize de novo para terminar.':
      'Sync canceled. Some tracks may have been added; sync again to finish.',
  'Autorizar Last.fm': 'Authorize Last.fm',
  'Concluir após autorizar no navegador':
      'Complete after authorizing in browser',
  'Mostrar o que está tocando': 'Show what is playing',
  'Ativar scrobbling': 'Enable scrobbling',
  'Envia o que você ouve, inclusive o que ficou na fila sem internet.':
      'Sends what you play, including what was queued while offline.',
  'Ver fila de envios': 'See submission queue',
  'Pasta deste computador': 'Folder on this computer',
  'Arquivos deste computador': 'Files on this computer',
  'Idioma': 'Language',
  'Idioma do aplicativo': 'App language',
  'Início': 'Home',
  'Biblioteca': 'Library',
  'Descobrir': 'Discover',
  'Adicione músicas para começar a descobrir.':
      'Add music to start discovering.',
  'Não foi possível montar esta página.':
      'This page could not be put together.',
  'Vendo o que você ainda não ouviu…':
      'Looking for what you have not heard yet…',
  'Sortear a página de novo': 'Shuffle this page',
  'Escolha pelo acaso': 'Leave it to chance',
  'Mapa da sua coleção': 'Map of your collection',
  'Quanto você já ouviu de cada gênero, por década.':
      'How much of each genre you have heard, by decade.',
  'Tocar o que falta': 'Play the rest',
  'Perto do que você tem ouvido': 'Close to what you have been playing',
  'Você amava e esqueceu': 'Loved and forgotten',
  'Termine a discografia': 'Finish the discography',
  'Tocar agora': 'Play now',
  'Sortear outro': 'Draw another',
  'Ouvido': 'Heard',
  'Falta ouvir': 'Not heard',
  'Usar apenas dados locais': 'Use only local data',
  'ListenBrainz desconectado': 'ListenBrainz disconnected',
  'Toda a conta': 'Whole account',
  'Reconecte o Last.fm.': 'Reconnect Last.fm.',
  'Scrobble ignorado pelo Last.fm.': 'Scrobble ignored by Last.fm.',
  'Informe seu token ListenBrainz.': 'Enter your ListenBrainz token.',
  'Preparando backup…': 'Preparing the backup…',
  'Concluindo arquivo…': 'Finishing the file…',
  'Backup danificado.': 'The backup is damaged.',
  'Backup incompleto.': 'The backup is incomplete.',
  'Backup excede 16 GB.': 'The backup is larger than 16 GB.',
  'Backup antigo excede 128 MB.': 'The old backup is larger than 128 MB.',
  'Capas duplicadas ou limite excedido.':
      'Duplicate covers or limit exceeded.',
  'Arquivo ausente': 'Missing file',
  'Arquivo incompleto': 'Incomplete file',
  'Conecte novamente a conta Microsoft pelo navegador.':
      'Connect the Microsoft account again in the browser.',
  'Reconecte a conta Microsoft pelo navegador.':
      'Reconnect the Microsoft account in the browser.',
  'Artista desconhecido': 'Unknown artist',
  'As playlists do app e os arquivos M3U8 desta pasta ficam iguais. Dentro do OneDrive, elas chegam ao Symfonium no celular, e o que mudar lá volta para cá.':
      'The playlists of the app and the M3U8 files of this folder stay equal. Inside OneDrive, they reach Symfonium on the phone, and what changes there comes back here.',
  'A imagem com o mesmo nome da playlist, ao lado do arquivo, vira a capa.':
      'A picture with the same name as the playlist, beside its file, becomes the cover.',
  'Salvar na pasta as playlists criadas no app':
      'Save playlists created in the app to the folder',
  'Sincronizando…': 'Syncing…',
  'Mudar pasta': 'Change folder',
  'Parar de sincronizar': 'Stop syncing',
  'Usar esta pasta?': 'Use this folder?',
  'Usar pasta': 'Use folder',
  'Pasta de playlists': 'Playlist folder',
  'Salvar na pasta de playlists': 'Save to the playlist folder',
  'Apagar também o arquivo e a capa da pasta de playlists':
      'Also delete the file and the cover in the playlist folder',
  'Em uma pasta sincronizada, saem também dos outros aparelhos.':
      'In a synchronized folder, they leave the other devices too.',
  'A capa ficou na pasta: não foi possível apagar.':
      'The cover stayed in the folder: it could not be deleted.',
  'A pasta de playlists não foi encontrada.':
      'The playlist folder was not found.',
  'A pasta de playlists está vazia. Confira se o OneDrive terminou de carregar.':
      'The playlist folder is empty. Check whether OneDrive finished loading.',
  'Não foi possível sincronizar as playlists.':
      'Could not sync the playlists.',
  'Não foi possível abrir esta pasta.': 'Could not open this folder.',
  'Backup automático': 'Automatic backup',
  'Biblioteca, playlists, favoritos, histórico, fila, preferências e fontes. Só com o app aberto e nada tocando.':
      'Library, playlists, favorites, history, queue, preferences and sources. Only with the app open and nothing playing.',
  'Todo dia': 'Every day',
  'Toda semana': 'Every week',
  'Quantos guardar': 'How many to keep',
  'O mais antigo sai quando entra um novo.':
      'The oldest one leaves when a new one arrives.',
  'No mesmo disco do app. Uma pasta no OneDrive protege também se o computador falhar.':
      'On the same disk as the app. A folder in OneDrive also protects you if the computer fails.',
  'Fazendo backup…': 'Making the backup…',
  'Fazer backup agora': 'Back up now',
  'Usar a pasta do app': 'Use the app folder',
  'Nenhum backup guardado ainda.': 'No backup kept yet.',
  'Backups guardados': 'Kept backups',
  'Backup restaurado': 'Backup restored',
  'Tudo já estava como no backup.':
      'Everything was already as in the backup.',
  'As senhas não puderam ser guardadas neste computador. Conecte as contas de novo em Integrações e em Fontes.':
      'The passwords could not be kept on this computer. Connect the accounts again in Integrations and in Sources.',
  'Como estava antes ficou guardado na lista de backups.':
      'How it was before is kept in the list of backups.',
  'Reinicie o app antes de conectar as fontes restauradas.':
      'Restart the app before connecting the restored sources.',
  'Backup em um arquivo seu': 'Backup in a file of yours',
  'Escolha o conteúdo e onde salvar. Capas são opcionais, e contas e sessões exigem senha. Músicas e downloads não são incluídos.':
      'Choose the content and where to save it. Covers are optional, and accounts and sessions require a password. Music and downloads are not included.',
  'Os itens selecionados entram sem apagar o que já existe. Playlists iguais não se repetem, e as diferentes entram com outro nome.':
      'The selected items are added without erasing what exists. Equal playlists are not repeated, and different ones get another name.',
  'Conferindo o backup…': 'Checking the backup…',
  'Guardando como está agora…': 'Saving how it is now…',
  'Não foi possível fazer o backup automático. Confira a pasta e o espaço no disco.':
      'Could not make the automatic backup. Check the folder and the disk space.',
  'Não foi possível guardar uma cópia de como está agora, então nada foi restaurado. Confira o espaço no disco.':
      'Could not save a copy of how it is now, so nothing was restored. Check the disk space.',
  'Excluir várias playlists': 'Delete several playlists',
  'Buscar playlists': 'Search playlists',
  'Apagar também os arquivos e as capas da pasta de playlists':
      'Also delete the files and the covers in the playlist folder',
  'As músicas não são apagadas.': 'Songs are not deleted.',
  'Suas seleções': 'Your selections',
  'Suas playlists': 'Your playlists',
  'Automáticas': 'Automatic',
  'Busca e ordenação': 'Search and order',
  'Quase lá': 'Almost there',
  'Álbuns que você ouviu quase inteiros.': 'Albums you heard almost to the end.',
  'Nesta semana, em outros anos': 'This week, in other years',
  'Disponível offline': 'Available offline',
  'Selecionar tudo na página': 'Select everything on the page',
  'Selecionar um item': 'Select an item',
  'clique': 'click',
  'Limpar a seleção ou a busca, sair da tela cheia':
      'Clear the selection or the search, leave full screen',
  'Cor da capa na janela toda': 'Color of the cover over the whole window',
  'Tempo de música': 'Time of music',
  'Tempo': 'Time',
  'Pasta': 'Folder',
  'Tocar': 'Play',
  'Arrastar para reordenar': 'Drag to reorder',
  'Últimos 7 dias': 'Last 7 days',
  'Últimos 30 dias': 'Last 30 days',
  'Últimos 3 meses': 'Last 3 months',
  'Último ano': 'Last year',
  'Dados da internet': 'Data from the internet',
  'Recomendações e histórico': 'Recommendations and history',
  'Esquecer': 'Forget',
  'Envios, favoritos e reproduções lidas':
      'Submissions, favorites and plays already read',
  'Perfil, importação e dados salvos': 'Profile, import and saved data',
  'Gêneros de artistas': 'Artist genres',
  'Guardar em Playlists': 'Save in Playlists',
  'Buscar no histórico': 'Search the history',
  'Fechar busca': 'Close search',
  'Nada tocou neste período.': 'Nothing was played in this period.',
  'Não foi possível carregar o histórico.': 'Could not load the history.',
  'Nenhuma faixa corresponde à busca.': 'No track matches the search.',
  'Ouvir': 'Listen',
  'Você': 'You',
  'A seguir': 'Up next',
  'Ver letra': 'View lyrics',
  'Tocando agora': 'Now playing',
  'Playlist': 'Playlist',
  'As páginas ficam em um menu à esquerda, no lugar da barra de cima.':
      'The pages are in a menu on the left, instead of the top bar.',
  'Todos': 'All',
  'Artistas': 'Artists',
  'Álbuns': 'Albums',
  'Favoritos': 'Favorites',
  'Histórico': 'History',
  'Configurações': 'Settings',
  'Mais': 'More',
  'Bom dia': 'Good morning',
  'Boa tarde': 'Good afternoon',
  'Boa noite': 'Good evening',
  'Visual 4.0': 'Design 4.0',
  'Cores Papel e coral': 'Paper and coral colors',
  'Desligue para voltar às cores da versão 3':
      'Turn off to go back to the version 3 colors',
  'Desligado: navegação no topo da versão 4':
      'Off: version 4 top navigation',
  'Aparência': 'Appearance',
  'Reprodução': 'Playback',
  'Fontes': 'Sources',
  'Dados': 'Data',
  'Navegação e início': 'Navigation and home',
  'Ícones': 'Icons',
  'Pacote de ícones': 'Icon pack',
  'Atual · Material Symbols': 'Current · Material Symbols',
  'Estilo dos ícones': 'Icon style',
  'Preenchido': 'Filled',
  'Contorno': 'Outlined',
  'Prévia dos ícones': 'Icon preview',
  'A escolha se aplica imediatamente e fica salva neste dispositivo.':
      'Your choice applies immediately and is saved on this device.',
  'Tema e cores': 'Theme and colors',
  'Visual da reprodução': 'Now playing design',
  'Capas e fundo': 'Covers and background',
  'Informações e acessibilidade': 'Information and accessibility',
  'Tipografia e letras': 'Typography and lyrics',
  'Restaurar aparência': 'Reset appearance',
  'Página inicial · personalizar seções': 'Home · customize sections',
  'Personalize o Music Time': 'Customize Music Time',
  'Tema': 'Theme',
  'Escuro': 'Dark',
  'Claro': 'Light',
  'Sistema': 'System',
  'Cor de destaque': 'Accent color',
  'Azul': 'Blue',
  'Verde': 'Green',
  'Violeta': 'Violet',
  'Rosa': 'Pink',
  'Âmbar': 'Amber',
  'Turquesa': 'Teal',
  'Formato da capa': 'Cover shape',
  'Arredondada': 'Rounded',
  'Quadrada': 'Square',
  'Circular': 'Circle',
  'Posição da capa': 'Cover position',
  'Esquerda': 'Left',
  'Direita': 'Right',
  'Acima das informações': 'Above information',
  'Tamanho da capa': 'Cover size',
  'Tamanho do nome da música': 'Song title size',
  'Tamanho do nome': 'Title size',
  'Som': 'Sound',
  'Painéis': 'Panels',
  'Onde está o arquivo': 'Where the file is',
  'Menu da faixa': 'Track menu',
  'Anterior e próxima': 'Previous and next',
  'Linha': 'Line',
  'Tempos': 'Times',
  'Mais opções': 'More options',
  'Fora da barra': 'Out of the bar',
  'Organizar a barra': 'Organize the bar',
  'Ligado': 'On',
  'Nome da música': 'Song title',
  'Tamanhos': 'Sizes',
  'Segunda linha': 'Second line',
  'Organizar os botões': 'Organize the buttons',
  'Tamanho do artista e do álbum': 'Artist and album size',
  'Fundo': 'Background',
  'Sólido': 'Solid',
  'Cores da capa': 'Cover colors',
  'Capa desfocada': 'Blurred cover',
  'Intensidade do fundo': 'Background intensity',
  'Mostrar fila lateral': 'Show side queue',
  'No Now Playing quando houver espaço suficiente.':
      'In Now Playing when enough space is available.',
  'Mostrar álbum nas informações': 'Show album information',
  'Animações de vinil e cassete': 'Vinyl and cassette animations',
  'Reduzir movimento': 'Reduce motion',
  'A preferência de acessibilidade do sistema também é respeitada.':
      'The system accessibility preference is also respected.',
  'Textos da interface': 'Interface text',
  'Títulos': 'Headings',
  'Textos e campos': 'Text and fields',
  'Informações secundárias': 'Secondary information',
  'Menu lateral': 'Sidebar',
  'Letras': 'Lyrics',
  'Espaçamento das letras': 'Lyrics spacing',
  'Restaurar padrões visuais': 'Restore visual defaults',
  'Equalizador': 'Equalizer',
  'Controles e letras': 'Controls and lyrics',
  'Mostrar shuffle e repetição': 'Show shuffle and repeat',
  'Mostrar controle de volume': 'Show volume control',
  'Mostrar barra de progresso': 'Show progress bar',
  'Mostrar tempos da faixa': 'Show track times',
  'Rolagem automática das letras': 'Auto-scroll lyrics',
  'Sua coleção': 'Your collection',
  'Baixar fotos de artistas automaticamente':
      'Automatically download artist photos',
  'Consulta o nome do artista no TheAudioDB e salva a foto neste dispositivo. Fotos já baixadas funcionam offline.':
      'Looks up the artist in TheAudioDB and saves the photo on this device. Saved photos work offline.',
  'Os arquivos originais são preservados. Biblioteca e fila ficam salvas neste dispositivo.':
      'Original files are preserved. Your library and queue are saved on this device.',
  'Janela e segundo plano': 'Window and background',
  'Ao fechar, manter na bandeja': 'Keep in tray when closing',
  'Use Sair no menu da bandeja para encerrar o aplicativo.':
      'Use Exit in the tray menu to quit the app.',
  'Minimizar para a bandeja': 'Minimize to tray',
  'A reprodução continua com a janela oculta.':
      'Playback continues while the window is hidden.',
  'Os controles de mídia do Windows funcionam enquanto o app estiver aberto, inclusive na bandeja.':
      'Windows media controls work while the app is open, including in the tray.',
  'Provedor indisponível.': 'Provider unavailable.',
  'Downloads indisponíveis.': 'Downloads unavailable.',
  'Gestão de dados indisponível.': 'Data management unavailable.',
  'Músicas': 'Songs',
  'Artistas de álbum': 'Album artists',
  'Gêneros': 'Genres',
  'Anos': 'Years',
  'Décadas': 'Decades',
  'Pastas': 'Folders',
  'Disponíveis offline': 'Available offline',
  'Título': 'Title',
  'Artista': 'Artist',
  'Álbum': 'Album',
  'Duração': 'Duration',
  'Faixa / disco': 'Track / disc',
  'Ano': 'Year',
  'Formato': 'Format',
  'Fonte / conta': 'Source / account',
  'Favorito': 'Favorite',
  'Reproduções': 'Play count',
  'Última reprodução': 'Last played',
  'Data de adição': 'Date added',

  'Visualização': 'View',
  'Lista compacta': 'Compact list',
  'Carrossel': 'Carousel',
  'Grade compacta': 'Compact grid',
  'Lista detalhada': 'Detailed list',
  'Escolher colunas': 'Choose columns',
  'Alternar grade / lista de coleções': 'Toggle collection grid / list',
  'Densidade confortável': 'Comfortable density',
  'Densidade compacta': 'Compact density',
  'Capas pequenas': 'Small covers',
  'Capas grandes': 'Large covers',
  'Ordem decrescente': 'Descending order',
  'Ordem crescente': 'Ascending order',
  'Atualizar biblioteca e offline': 'Refresh library and offline status',
  'Reproduzir': 'Play',
  'Reproduzir agora': 'Play now',
  'Aleatório': 'Shuffle',
  'Reproduzir aleatoriamente': 'Shuffle play',
  'Tocar a seguir': 'Play next',
  'Adicionar à fila': 'Add to queue',
  'Favoritar faixas': 'Favorite tracks',
  'Remover favoritos das faixas': 'Unfavorite tracks',
  'Favoritar coleção': 'Favorite collection',
  'Remover favorito da coleção': 'Unfavorite collection',
  'Ações da coleção': 'Collection actions',
  'Adicionar à playlist': 'Add to playlist',
  'Salvar seleção como playlist': 'Save selection as playlist',
  'Disponibilizar offline': 'Make available offline',
  'Discografia': 'Discography',
  'Faixas': 'Tracks',
  'Participações': 'Appearances',
  'Voltar aos artistas': 'Back to artists',
  'Voltar às coleções': 'Back to collections',
  'Limpar filtros': 'Clear filters',
  'Cancelar': 'Cancel',
  'Salvar': 'Save',
  'Fechar': 'Close',
  'Remover': 'Remove',
  'Confirmar': 'Confirm',
  'Adicionar': 'Add',
  'Continuar': 'Continue',
  'Sim': 'Yes',
  'Não': 'No',
  'Excluir': 'Delete',
  'Selecionar tudo': 'Select all',
  'Adicionar fonte': 'Add source',
  'OneDrive pessoal': 'Personal OneDrive',
  'Conectar Microsoft': 'Connect Microsoft',
  'Desconectar': 'Disconnect',
  'Sincronizar': 'Sync',
  'Remover fonte': 'Remove source',
  'Renomear fonte': 'Rename source',
  'Selecionar pasta': 'Select folder',
  'Detalhes da faixa': 'Track details',
  'Remover da fila': 'Remove from queue',
  'Criar playlist': 'Create playlist',
  'Importar M3U8': 'Import M3U8',
  'Exportar M3U8': 'Export M3U8',
  'Ouça novamente': 'Listen again',
  'Adicionados recentemente': 'Recently added',
  'Mais ouvidos': 'Most played',
  'Últimas reproduções': 'Recently played',
  'Feito para você': 'Made for you',
  'Fila de reprodução': 'Playback queue',
  'Pausar': 'Pause',
  'Próxima faixa': 'Next track',
  'Faixa anterior': 'Previous track',
  'Recolher menu lateral': 'Collapse sidebar',
  'Expandir menu lateral': 'Expand sidebar',
  'Obter chave da API Last.fm': 'Get a Last.fm API key',
  'Consultar minhas chaves': 'View my API keys',
  'Dados do perfil': 'Profile data',
  'Importar favoritos': 'Import loved tracks',
  'Importar últimas tocadas': 'Import recent tracks',
  'Importar dados do Last.fm?': 'Import Last.fm data?',
  'Armazenamento e cache': 'Storage and cache',
  'Atualizar tamanhos': 'Refresh sizes',
  'Limpar fotos de artistas': 'Clear artist photos',
  'Limpar downloads incompletos': 'Clear incomplete downloads',
  'Limpar fotos de artistas?': 'Clear artist photos?',
  'Limpar downloads incompletos?': 'Clear incomplete downloads?',
  'Limpar': 'Clear',
  'Neutro': 'Flat',
  'Reforço de graves': 'Bass boost',
  'Reforço de agudos': 'Treble boost',
  'Voz': 'Voice',
  'Clássica': 'Classical',
  'Eletrônica': 'Electronic',
  'Preset do equalizador': 'Equalizer preset',
  'Ajuste manual': 'Manual adjustment',
  'Salvar preset': 'Save preset',
  'Excluir preset': 'Delete preset',
  'Nome do preset': 'Preset name',
  'Personalizado': 'Custom',
  'Atualizar ao abrir o app': 'Update when the app opens',
  'Atualizar agora': 'Update now',
  'Atualizando dados': 'Updating data',
  'Faixa confirmada': 'Track confirmed',
  'Alterar faixa confirmada': 'Change confirmed track',
  'Recolher faixa confirmada': 'Collapse confirmed track',
  'Escolher modelos': 'Choose templates',
  'Modelos do Feito para você': 'Made for you templates',
  'Mixes por humor': 'Mood mixes',
  'Humores': 'Moods',

  'Escolher capa da playlist': 'Choose playlist cover',
  'Remover capa personalizada': 'Remove custom cover',
  'Quantidade de faixas': 'Track count',
  'Revisar metadados do álbum': 'Review album metadata',
  'Escolher capa do álbum': 'Choose album cover',
  'Restaurar capa da fonte': 'Restore source cover',
  'Revisar faixas': 'Review tracks',
  'Valores diferentes; mantenha desmarcado para preservar':
      'Mixed values; leave unchecked to preserve',
  'Só os campos marcados mudam, em todas as faixas do álbum. Títulos, artistas e números das faixas continuam iguais, e os arquivos não são alterados.':
      'Only the checked fields change, on every track of the album. Titles, artists and track numbers stay the same, and your files are not changed.',
  'Salvar fila como playlist': 'Save queue as playlist',
  'Barra lateral': 'Sidebar',
  'Restaurar barra lateral': 'Restore sidebar',
  'Organize os itens da barra lateral. Configurações permanece disponível no rodapé.':
      'Organize sidebar items. Settings remains available in the footer.',
  'Faixa esperada': 'Expected track',
  'Usar': 'Use',
  'As sugestões usam título, artista, duração e nome do arquivo. Confirme a gravação correta.':
      'Suggestions use title, artist, duration and file name. Confirm the correct recording.',
  'Mover para cima': 'Move up',
  'Mover para baixo': 'Move down',
  'Este recurso do Last.fm exige uma conta Pro. Os dados salvos foram preservados.':
      'This Last.fm feature requires a Pro account. Saved data was preserved.',
  'Favorito salvo no app. O envio de favoritos ao Last.fm exige conta Pro.':
      'Favorite saved in the app. Sending favorites to Last.fm requires a Pro account.',
  'Conta grátis: o app mostra só os dados do Last.fm já salvos.':
      'Free account: the app only shows the Last.fm data already saved.',
  'Novas recomendações do Last.fm exigem conta Pro. Usando sua biblioteca.':
      'New Last.fm recommendations require a Pro account. Using your library.',
  'Não há dados salvos do Last.fm para este mix. Atualizá-los exige conta Pro.':
      'There is no saved Last.fm data for this mix. Updating it requires a Pro account.',
  'Favoritos pendentes continuam salvos no app.':
      'Pending favorites stay saved in the app.',
  'Requer Last.fm Pro': 'Requires Last.fm Pro',
  'Disponível quando a opção de conta Pro estiver ativada em Avançado.':
      'Available when the Pro account option is turned on under Advanced.',
  'Minha conta Last.fm é Pro': 'My Last.fm account is Pro',
  'Ative somente se sua conta tiver a assinatura Pro. O app não consegue verificar o tipo da conta.':
      'Turn on only if your account has a Pro subscription. The app cannot check the account type.',
  'Desde dezembro de 2026, contas grátis do Last.fm permitem conectar, enviar a música atual e fazer scrobbling. Os outros recursos exigem Pro, e os dados já salvos continuam no app.':
      'Since December 2026, free Last.fm accounts can connect, send now playing and scrobble. Other features require Pro, and data already saved stays in the app.',
  'Entendi': 'Got it',
  'Dados salvos do Last.fm': 'Saved Last.fm data',
  'Exporta em CSV os favoritos, recentes, rankings, relatórios e artistas relacionados guardados neste computador, sem chaves nem sessões. O backup do app não inclui esses dados.':
      'Exports to CSV the loved tracks, recent plays, rankings, reports and related artists saved on this computer, without keys or sessions. The app backup does not include this data.',
  'Exportar dados salvos do Last.fm': 'Export saved Last.fm data',
  'Não há dados salvos do Last.fm para exportar.':
      'There is no saved Last.fm data to export.',
  'Dados do Last.fm exportados.': 'Last.fm data exported.',
  'Também apaga a chave da API e os dados salvos do Last.fm. Criar outra chave exige conta Pro.':
      'Also removes the API key and saved Last.fm data. Creating another key requires a Pro account.',
  'Ver os downloads na Biblioteca': 'See the downloads in the Library',
  'As músicas continuam na biblioteca e nas playlists. Só a cópia deste computador é apagada.':
      'The songs stay in the library and in playlists. Only the copy on this computer is deleted.',
  'O que está tocando agora não foi removido.':
      'What is playing now was not removed.',
  'Último uso': 'Last used',
  'Remover os downloads do álbum': 'Remove the album downloads',
  'Na fila': 'Queued',
  'Não manter offline': 'Stop keeping offline',
  'Deixa de manter estas faixas offline. As que você baixou por outra playlist ou seleção continuam.':
      'Stops keeping these tracks offline. The ones downloaded by another playlist or selection stay.',
  'Playlists e seleções': 'Playlists and selections',
  'some após 30 dias sem uso ou no limite de espaço':
      'clears after 30 days without use or at the space limit',
  'O cache guarda sozinho o que você ouve e as próximas da fila.':
      'The cache keeps what you play and the next in the queue by itself.',
  'Nada baixado ainda. Use Disponibilizar offline no menu de uma faixa, álbum ou playlist.':
      'Nothing downloaded yet. Use Make available offline in the menu of a track, album or playlist.',
  'Nada encontrado nos downloads.': 'Nothing found in the downloads.',
  'em andamento': 'in progress',
  'parado': 'stopped',
  'parados': 'stopped',
  'Retomar todos': 'Resume all',
  'Playlist removida': 'Removed playlist',
  'Faixas escolhidas': 'Chosen tracks',
  'Buscar nos downloads': 'Search downloads',
  'Baixados': 'Downloaded',
  'Faixas baixadas': 'Downloaded tracks',
  'Downloads e cache': 'Downloads and cache',
  'Tamanho': 'Size',
  'Remover tudo': 'Remove all',
  'Remover encontrados': 'Remove found',
  'Remover download': 'Remove download',
  'Limite de 50 perfis AutoEQ.': 'Limit of 50 AutoEQ profiles.',
  'Limite de 50 presets.': 'Limit of 50 presets.',
  'Um perfil para cada saída de áudio': 'A profile for each audio output',
  'Fone, caixas e outros aparelhos guardam o próprio perfil, trocado quando a saída do sistema muda.':
      'Headphones, speakers and other devices keep their own profile, switched when the system output changes.',
  'Saída não identificada': 'Unidentified output',
  'Saída atual. Os ajustes abaixo valem só para ela.':
      'Current output. The settings below apply only to it.',
  'Saída atual. Os ajustes abaixo valem para todas as saídas.':
      'Current output. The settings below apply to every output.',
  'Usar o equalizador': 'Use the equalizer',
  'Perfil': 'Profile',
  'Pré-amplificação': 'Preamp',
  'Aumenta ou reduz o volume deste perfil. Use quando a saída ficar baixa ou alta demais.':
      'Raises or lowers the volume of this profile. Use it when the output is too quiet or too loud.',
  'Trechos muito altos podem distorcer.':
      'Very loud passages may distort.',
  'Sem risco de distorção.': 'No risk of distortion.',
  'Curva para caixas: corta o grave que elas não reproduzem e reforça a voz e o brilho.':
      'Curve for speakers: cuts the bass they cannot play and lifts voice and brightness.',
  'Curva do AutoEQ para o seu fone.': 'AutoEQ curve for your headphones.',
  'Cinco bandas que você também pode mudar abaixo.':
      'Five bands you can also change below.',
  'Caixas do computador': 'Computer speakers',
  'Alto-falantes de notebook': 'Laptop speakers',
  'Volume baixo': 'Low volume',
  'Traços arredondados e suaves.': 'Soft, rounded lines.',
  'Traços firmes e geométricos.': 'Firm, geometric lines.',
  'O conjunto padrão do app.': 'The default set of the app.',
  'Setas, menus e outros ícones de linha são iguais nos dois.':
      'Arrows, menus and other line icons are the same in both.',
  'Flutuante': 'Floating',
  'Flutuante com linha': 'Floating with line',
  'Ilhas': 'Islands',
  'Capa ao fundo': 'Cover behind',
  'Duas linhas': 'Two lines',
  'Largura total': 'Full width',
  'Compacta': 'Compact',
  'Cartão': 'Card',
  'Em destaque': 'Accent',
  'Voltar ao padrão': 'Back to default',
  'Estilo da barra de reprodução': 'Player bar style',
  'Movimento e transparência': 'Motion and transparency',
  'Fonte dos títulos': 'Title font',
  'Fonte dos textos': 'Text font',
  'Usada também nos menus, botões e campos.':
      'Also used in menus, buttons and fields.',
  'Nome da faixa, menus e campos': 'Track name, menus and fields',
  'Artista, duração e descrições': 'Artist, duration and descriptions',
  'Tamanho dos títulos': 'Title size',
  'Nomes de páginas, seções, álbuns e artistas.':
      'Names of pages, sections, albums and artists.',
  'Tamanho dos textos': 'Text size',
  'Nomes de faixas, botões e campos.': 'Track names, buttons and fields.',
  'Tamanho das informações secundárias': 'Secondary information size',
  'Descrições, durações e legendas.':
      'Descriptions, durations and captions.',
  'Tamanho do menu': 'Menu size',
  'Abas do topo e menu lateral.': 'Top tabs and sidebar.',
  'Tamanho das letras': 'Lyrics size',
  'Espaço entre as linhas': 'Line spacing',
  'O que aparece atrás de todas as páginas.':
      'What shows behind every page.',
  'Cor lisa': 'Plain color',
  'Degradês suaves com a cor principal da capa. Sem capa, vale a cor de destaque.':
      'Soft gradients with the main color of the cover. Without a cover, the accent color is used.',
  'A própria capa, fora de foco. Sem capa, a página fica lisa.':
      'The cover itself, out of focus. Without a cover, the page is plain.',
  'A cor do tema, sem imagem.': 'The theme color, without a picture.',
  'Intensidade': 'Intensity',
  'Em janelas estreitas ela fica acima.':
      'In narrow windows it goes above.',
  'Em relação ao espaço livre da página.':
      'Relative to the free space of the page.',
  'Este estilo mostra só as letras. O tamanho delas está em Letras, logo abaixo.':
      'This style shows only the lyrics. Their size is under Lyrics, right below.',
  'Baixar as próximas da fila': 'Download the next in the queue',
  'Faixas preparadas antes de tocar.': 'Tracks prepared before they play.',
  'Nomes e cópias': 'Names and copies',
  'Juntar nomes de artistas iguais': 'Join equal artist names',
  'Ignora maiúsculas e espaços a mais. Para os outros casos, use Mesclar no artista.':
      'Ignores capital letters and extra spaces. For other cases, use Merge on the artist.',
  'Juntar cópias do mesmo álbum': 'Join copies of the same album',
  'Compara as faixas e a duração. Edições diferentes continuam separadas.':
      'Compares tracks and durations. Different editions stay separate.',
  'Barra do topo transparente': 'Transparent top bar',
  'A página passa desfocada por baixo dela.':
      'The page passes under it, blurred.',
  'Barra de reprodução transparente': 'Transparent player bar',
  'Se a rolagem engasgar, desligue as duas.':
      'If scrolling stutters, turn both off.',
  'Disco girando em Tocando agora': 'Spinning record in Now playing',
  'No estilo Vinil, enquanto a música toca.':
      'In the Vinyl style, while music plays.',
  'Tira as animações do app. A opção do sistema também vale.':
      'Removes the animations of the app. The system option also applies.',
  'Tema, cores, ícones e fontes voltam ao padrão. O idioma, a biblioteca e as playlists não mudam.':
      'Theme, colors, icons and fonts go back to default. Language, library and playlists do not change.',
  'Tocando agora, menu, barra de reprodução, movimento e transparência voltam ao padrão. A biblioteca e as playlists não mudam.':
      'Now playing, menu, player bar, motion and transparency go back to default. Library and playlists do not change.',
  'Neste computador': 'On this computer',
  'Fontes na biblioteca': 'Sources in the library',
  'Nenhuma fonte adicionada.': 'No source added.',
  'Ocultar só tira da vista: nada é apagado.':
      'Hiding only removes it from view: nothing is deleted.',
  'Nuvem': 'Cloud',
  'Volume': 'Volume',
  'Barra de progresso': 'Progress bar',
  'O ListenBrainz não reconheceu este token. Copie o User token em listenbrainz.org/settings. Se acabou de criar a conta ou trocar o token, aguarde e tente novamente. Nenhum dado foi enviado.':
      'ListenBrainz did not recognize this token. Copy the User token at listenbrainz.org/settings. If you just created the account or changed the token, wait and try again. No data was sent.',
  'Impede novas consultas de metadados, rankings e similaridades. Dados já salvos continuam disponíveis. Os envios de reproduções e favoritos são controlados separadamente abaixo.':
      'Stops new lookups of genres, charts and similar artists. Saved data stays available. Sending plays and favorites is set separately below.',
  'Consultar dados do Last.fm': 'Look up Last.fm data',
  'Sem artista ou álbum': 'Without artist or album',
  'Sem duração': 'Without duration',
  'Não foi possível atualizar as fontes.': 'Could not update the sources.',
  'Atualizando gêneros…': 'Updating genres…',
  'Atualizando a ordenação…': 'Updating the sort order…',
  'Aguarde os downloads terminarem': 'Wait for the downloads to finish',
  'Backup maior que 128 MB.': 'Backup larger than 128 MB.',
  'Informe a senha do backup.': 'Enter the backup password.',
  'Playlist não encontrada': 'Playlist not found',
  'Filtro fora dos limites permitidos.':
      'Filter outside the allowed limits.',
  'O perfil precisa informar Preamp em dB.':
      'The profile must include Preamp in dB.',
  'Pastas não salvas': 'Folders not saved',
  'O acesso ao OneDrive expirou. Conecte novamente pelo navegador.':
      'OneDrive access expired. Connect again in the browser.',
  'Last.fm negou a consulta. Confira a privacidade do perfil ou autorize a conta.':
      'Last.fm denied the request. Check the profile privacy or authorize the account.',
  'Last.fm limitou as consultas. Aguarde e tente novamente.':
      'Last.fm is limiting requests. Wait and try again.',
  'Baseada nos dados carregados; histórico incompleto.':
      'Based on the loaded data; the history is incomplete.',
  'Agrupados dentro do intervalo escolhido; períodos do calendário podem estar parciais.':
      'Grouped inside the chosen range; calendar periods may be partial.',
};
