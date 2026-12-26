<p align="center">
  <img src="assets/branding/icon.svg" width="88" alt="Ícone do Music Time">
</p>

<h1 align="center">Music Time</h1>

<p align="center">
  Player pessoal para desktop, para a sua música: arquivos locais, pastas de rede e servidores de mídia.<br>
  Windows · Ubuntu · macOS (prévia)
</p>

<p align="center">
  <a href="https://github.com/eugilvando/Music-Time-Player/releases/tag/v5.2.3"><b>Baixar a 5.2.3</b></a> ·
  <a href="https://eugilvando.github.io/Music-Time-Player/">Site</a> ·
  <a href="CHANGELOG.md">Notas de todas as versões (inglês)</a> ·
  <a href="README.md">English</a>
</p>

![Início](docs/images/pt/home.webp)

![Descobrir: álbum do dia e quanto da biblioteca você já ouviu](docs/images/pt/discover.webp)

## Telas

| Biblioteca | Músicas |
| --- | --- |
| ![Biblioteca](docs/images/pt/library.webp) | ![Músicas](docs/images/pt/songs.webp) |

| Álbuns | Artistas |
| --- | --- |
| ![Álbuns](docs/images/pt/albums.webp) | ![Artistas](docs/images/pt/artists.webp) |

| Gêneros | Um artista |
| --- | --- |
| ![Gêneros](docs/images/pt/genres.webp) | ![Página de um artista](docs/images/pt/artist.webp) |

| Tocando agora | Letras |
| --- | --- |
| ![Tocando agora, estilo vinil](docs/images/pt/now-playing.webp) | ![Tocando agora com a letra](docs/images/pt/lyrics.webp) |

| Estatísticas | Playlists |
| --- | --- |
| ![Estatísticas](docs/images/pt/statistics.webp) | ![Playlists](docs/images/pt/playlists.webp) |

| Pastas | Em tons de uma cor só |
| --- | --- |
| ![Pastas da biblioteca](docs/images/pt/folders.webp) | ![Início com Dar um tchan desligado](docs/images/pt/home-calm.webp) |

![Início no tema escuro](docs/images/pt/home-dark.webp)

<sub>Telas da versão 5.2.0 com uma biblioteca fictícia de demonstração.</sub>

## Recursos

- **Visual:** cards coloridos e números grandes no claro e no escuro, escolhidos numa página de boas-vindas, navegação no topo com grupos que você organiza (ou o menu lateral clássico), barra do player flutuante, fila e letras em painéis flutuantes e tela cheia redesenhada.
- **Fontes:** pastas e arquivos do computador, WebDAV, Jellyfin, Emby e compartilhamentos SMB do Windows. OneDrive e Google Drive são opcionais, com o seu próprio ID de aplicativo.
- **Biblioteca:** músicas, álbuns, artistas, gêneros, anos e pastas, com busca, filtros e edição de metadados que não altera os seus arquivos.
- **Descobrir:** álbum do dia, disco às cegas, uma hora inédita, mapa dos seus gêneros por década, favoritos esquecidos e discografias incompletas.
- **Reprodução:** fila, as últimas filas para retomar, fila inteligente e Smart Flow, faixas emendadas sem pausa ou com crossfade, volume igual por faixa ou álbum, equalizador de 5 bandas com pré-amplificação e perfis para caixas, importação AutoEQ, um perfil por saída de áudio e timer para dormir.
- **Playlists:** manuais e inteligentes por regras, importação e exportação M3U8, pasta sincronizada com o celular (OneDrive e Symfonium) com capas, playlists automáticas, playlists geradas que podem ser editadas, juntadas e refeitas, uma capa desenhada para cada uma, mix de artista, rádios feitas com a sua biblioteca (gênero, década, faixa, álbum, favoritas e descoberta) e playlists da sua escuta (mais ouvidas, em alta, novidades do período, álbuns do período, lado B e outras).
- **Offline:** downloads, cache automático e um modo offline que mostra só o que toca sem conexão e liga sozinho.
- **Letras:** locais, embutidas e online, com rolagem sincronizada.
- **Extras:** estatísticas, *Seu ano em música*, um só histórico com o que você ouviu em outros apps, números da semana e da biblioteca, Last.fm, ListenBrainz, MusicBrainz, saúde da biblioteca com exportação CSV e backups automáticos ou seletivos.
- **Desktop:** músicas e playlists arrastadas para a janela ou abertas com o app, iniciar com o sistema, controles de mídia do sistema, bandeja, atalhos de teclado (`F1`), atalhos globais no Windows e mini player no Windows e no Linux. Versões novas são baixadas e conferidas pelo app quando você pede, e instaladas por ele no Windows.
- **Aparência:** tema claro, escuro ou do sistema, oito cores de destaque, colorido ou em tons de uma cor só, ou a cor do álbum tocando, degradês com as cores da capa, dez modelos de barra do player, em blocos que você organiza, estilo vinil em Tocando agora, 18 Google Fonts incluídas, três pacotes de ícones com tamanho ajustável, português do Brasil e inglês.

## Instalação

| Sistema | Pacote | Observações |
| --- | --- | --- |
| Windows x64 | `MusicTime-Setup-5.2.3.exe` | Plataforma principal. |
| Ubuntu 24.04 amd64 | `music-time-preview_5.2.3-0ubuntu1_amd64.deb` | [Guia](docs/ubuntu-preview.md) |
| macOS 12+ (Intel e Apple Silicon) | `MusicTime-5.2.3-macos-preview.zip` | Experimental. [Guia](docs/platform-previews.md) |

Os pacotes **não têm assinatura de código**, então o sistema pode pedir confirmação. Confira antes o arquivo SHA256 da release.

Depois abra **Configurações → Fontes e biblioteca**, adicione uma pasta ou um servidor, sincronize e toque. O idioma inicial é inglês: mude em **General and appearance → Language**. Fechar a janela mantém o app na bandeja; use **bandeja → Sair** para encerrar.

## Nuvem com ID próprio

OneDrive (contas pessoais) e Google Drive exigem **o seu próprio Client ID OAuth**; nenhum vem incluído. Eles só aparecem em **Adicionar fonte** depois de ligar **Configurações → Fontes e biblioteca → Avançado → Nuvem com ID próprio**. Quem já tinha um ID ou uma conta continua com tudo como estava. O Google Drive usa o escopo restrito e somente leitura `drive.readonly`. Passo a passo (inglês): [configurar fontes](docs/provider-setup.md).

## Limites atuais

- A 5.2.3 foi validada no GitHub Actions e em pré-releases no Windows. A pasta de playlists foi testada em um computador Windows real, com OneDrive. Nem todas as telas, aparelhos e contas de nuvem foram.
- Contas grátis do Last.fm só fazem scrobbling e enviam a música atual; rankings e recomendações vêm do ListenBrainz (opcional) ou de dados já salvos.
- O macOS ainda não foi validado em um Mac real.
- Não há serviço de streaming, músicas incluídas nem servidor próprio do Music Time.
- Tags de arquivos remotos WAV, AAC e WMA não são lidas.

## Documentação (inglês)

[Compilar](docs/building.md) · [Backups](docs/backup.md) · [Estatísticas de escuta](docs/listening-insights.md) · [Integrações](docs/optional-integrations.md) · [Privacidade e dados](docs/privacy-and-data.md) · [Segurança](SECURITY.md)

## Licença

[MIT](LICENSE) para o código próprio do Music Time. As dependências mantêm suas licenças: veja os [avisos de terceiros](THIRD_PARTY_NOTICES.md). Suas músicas e capas continuam sendo dos respectivos titulares.

Design: **Gilvando Souza**.
