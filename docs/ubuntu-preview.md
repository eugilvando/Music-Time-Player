# Music Time for Ubuntu 24.04 x64

The same application as on Windows, in a `.deb` package. The package, the launch command and the application identifier keep the word *preview* so that apt upgrades an installed copy and finds its existing profile. The application itself is called Music Time.

What the application does is in the [README](https://github.com/eugilvando/Music-Time-Player#features), and what changed in each version is in the [release notes](https://github.com/eugilvando/Music-Time-Player/blob/main/CHANGELOG.md).

## Install or upgrade

Close Music Time and make a backup in the app. Download the `.deb` and `SHA256SUMS-ubuntu.txt` from the [latest release](https://github.com/eugilvando/Music-Time-Player/releases/latest) into an empty folder, and run there:

```sh
sha256sum -c SHA256SUMS-ubuntu.txt
sudo apt update
sudo apt install ./music-time-preview_*_amd64.deb
music-time-preview
```

## What the desktop needs

- **Tray:** an active AppIndicator extension. The package recommends it, and the app checks for one before hiding the window. If the icon of an older launcher is stale, pin it again.
- **Output devices:** PulseAudio, or PipeWire with its PulseAudio interface, to detect the default output and use one equalizer profile per device. apt installs `pulseaudio-utils`.

## Graphics

The default mode uses X11 and OpenGL drawn by the processor (Mesa), which also works in virtual machines. Close the app to try another one:

```sh
MUSIC_TIME_RENDERER=software music-time-preview   # processor only, without OpenGL
MUSIC_TIME_RENDERER=hardware music-time-preview   # graphics card
```

## What was and was not tested

Each package is built on GitHub Actions, which runs the tests, installs the `.deb`, opens the app and checks the system media controls, with a virtual screen and audio output. Real speakers, the GNOME tray and real accounts need to be checked on your computer.

## Português

O mesmo aplicativo do Windows, em um pacote `.deb`. O nome interno mantém a palavra *preview* para atualizar a instalação que já existe e conservar o perfil.

Feche o Music Time, faça um backup pelo app, baixe o `.deb` e o `SHA256SUMS-ubuntu.txt` da [versão mais recente](https://github.com/eugilvando/Music-Time-Player/releases/latest) em uma pasta vazia e use os comandos acima. A bandeja precisa de uma extensão AppIndicator ativa. Se a imagem falhar ou ficar lenta, teste os outros dois modos gráficos. Áudio, bandeja e contas reais precisam ser conferidos no seu computador.
