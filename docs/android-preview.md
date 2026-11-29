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

## Limitações conhecidas

- Interface atual adaptada à largura menor; o desenho do protótipo Android ainda
  não foi aplicado.
- Exportar backup, M3U8 e CSV não funciona.
- Redefinir o app não funciona (use "Limpar dados" no Android).
- Perfis AutoEQ com filtros shelf são recusados.
- Google Drive pode não autenticar.
