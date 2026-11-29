# Android preview 3.2.0 (teste)

Prévia para uso pessoal, gerada pelo workflow **Android preview** no branch
`preview/android-3.2.0`. Não é um release e não altera a versão desktop.

## Instalar

1. No GitHub: Actions → Android preview → execução mais recente aprovada.
2. Baixe o artefato `music-time-android-3.2.0-preview` e extraia o ZIP.
3. Abra o APK e autorize a instalação de apps dessa origem.

O pacote é `io.github.eugilvando.musictime.preview`. A chave de assinatura fica
no cache do Actions; se o cache expirar, desinstale a prévia antes de instalar a
nova.

## Roteiro de teste

1. Abrir o app e trocar o idioma.
2. Restaurar um `.mtbackup` do computador (Configurações → Dados) ou conectar o
   OneDrive com código. Depois, fechar e abrir o app.
3. Adicionar uma pasta de músicas do celular.
4. Tocar 1 hora com a tela apagada: arquivo local e OneDrive, passando por
   várias faixas.
5. Notificação e tela de bloqueio: pausar, avançar, voltar e mover a posição.
6. Ligação, alarme, fone e Bluetooth (conectar e desconectar).
7. Trocar entre Wi-Fi e dados móveis; ativar a economia de bateria.
8. Fechar o app pela lista de recentes.
9. Equalizador de 5 bandas.
10. Interface: abas Início, Biblioteca, Buscar e Ajustes; mini player; tela
    Tocando agora; folhas Fila, Letras, Fluxos, Timer e Ações; botão Voltar do
    Android.

## Interface do protótipo

O Android usa a interface própria de `lib/presentation/mobile/`; o desktop não
muda. As páginas de categorias (Músicas, Artistas, Playlists, Histórico etc.) e
as páginas internas dos Ajustes são as mesmas do desktop, abertas dentro da nova
navegação. O teste `test/android_interface_3_2_test.dart` percorre as telas em
360 px, em português e inglês.

Diferenças em relação ao protótipo:

- "Baixar somente no Wi-Fi" não aparece: a função ainda não existe no app.
- A tela de controles do sistema não é uma tela do app: o Android desenha a
  notificação e a tela de bloqueio.
- Os Ajustes têm mais linhas, para alcançar todas as páginas já existentes.

## Limitações conhecidas

- A aparência ainda não foi conferida em um aparelho real.
- Exportar backup, M3U8 e CSV não funciona.
- Redefinir o app não funciona (use "Limpar dados" no Android).
- Perfis AutoEQ com filtros shelf são recusados.
- Google Drive pode não autenticar.
