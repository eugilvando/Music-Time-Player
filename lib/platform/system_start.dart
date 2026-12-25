import 'dart:io';

import 'package:path/path.dart' as p;

/// Whether the app opens with the computer, and how.
typedef SystemStart = ({bool enabled, bool tray});

/// What the app asks of the system: open with it and play the music files.
/// Nothing is written before the person turns it on, and the state is read
/// from the system itself, which can also change it.
class SystemIntegration {
  SystemIntegration({
    this.run = Process.run,
    String? system,
    String? executable,
    Map<String, String>? environment,
  }) : system = system ?? Platform.operatingSystem,
       executable = executable ?? Platform.resolvedExecutable,
       environment = environment ?? Platform.environment;

  final Future<ProcessResult> Function(String, List<String>) run;
  final String system, executable;
  final Map<String, String> environment;

  static const _runKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'Music Time';
  static const _desktopId = 'app.musictime.preview.desktop';
  static const _macId = 'app.musictime.start';

  /// The kinds of file the app opens, in the order of their icons inside the
  /// Windows program, and the extensions of each one.
  static const files = {
    'mp3': ['mp3'],
    'flac': ['flac'],
    'm4a': ['m4a'],
    'ogg': ['ogg'],
    'opus': ['opus'],
    'wav': ['wav'],
    'playlist': ['m3u8', 'm3u'],
    // At the end: the number of each icon is its place here.
    'aac': ['aac'],
  };
  static const _firstIcon = 201;
  static const _types = [
    'audio/mpeg',
    'audio/flac',
    'audio/x-flac',
    'audio/mp4',
    'audio/x-m4a',
    'audio/aac',
    'audio/x-aac',
    'audio/ogg',
    'audio/opus',
    'audio/x-opus+ogg',
    'audio/wav',
    'audio/x-wav',
    'audio/x-mpegurl',
    'audio/mpegurl',
    'application/vnd.apple.mpegurl',
  ];

  /// macOS has no tray icon of the app.
  bool get hasTray => system != 'macos';
  bool get choosesDefault => system != 'macos';

  File get _autostart => File(
    p.join(
      environment['XDG_CONFIG_HOME'] ??
          p.join(environment['HOME'] ?? '', '.config'),
      'autostart',
      _desktopId,
    ),
  );
  File get _launchAgent => File(
    p.join(
      environment['HOME'] ?? '',
      'Library',
      'LaunchAgents',
      '$_macId.plist',
    ),
  );

  Future<SystemStart> read() async {
    try {
      final String? command;
      if (system == 'windows') {
        final result = await run('reg', ['query', _runKey, '/v', _name]);
        command = result.exitCode == 0 ? '${result.stdout}' : null;
      } else {
        final file = system == 'macos' ? _launchAgent : _autostart;
        command = await file.exists() ? await file.readAsString() : null;
      }
      return (
        enabled: command != null,
        tray: command?.contains('--tray') ?? false,
      );
    } catch (_) {
      return (enabled: false, tray: false);
    }
  }

  Future<void> write(SystemStart value) async {
    if (system == 'windows') {
      final result = value.enabled
          ? await run('reg', [
              'add',
              _runKey,
              '/v',
              _name,
              '/t',
              'REG_SZ',
              '/d',
              '"$executable"${value.tray ? ' --tray' : ''}',
              '/f',
            ])
          : await run('reg', ['delete', _runKey, '/v', _name, '/f']);
      // Removing what is not there is not a failure.
      if (value.enabled && result.exitCode != 0) {
        throw ProcessException('reg', const [], 'refused', result.exitCode);
      }
      return;
    }
    final file = system == 'macos' ? _launchAgent : _autostart;
    if (!value.enabled) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.parent.create(recursive: true);
    await file.writeAsString(
      system == 'macos' ? _plist() : _desktop(value.tray),
      flush: true,
    );
  }

  /// The launcher chooses how to draw; the program alone does not.
  String get _launcher {
    const installed = '/usr/bin/music-time-preview';
    return executable.startsWith('/opt/') ? installed : executable;
  }

  String _desktop(bool tray) =>
      '''
[Desktop Entry]
Type=Application
Name=$_name
Exec="$_launcher"${tray ? ' --tray' : ''}
Icon=app.musictime.preview
Terminal=false
X-GNOME-Autostart-enabled=true
''';

  String _plist() {
    // .../Music Time.app/Contents/MacOS/music_time
    final bundle = p.dirname(p.dirname(p.dirname(executable)));
    final path = bundle
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    return '''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$_macId</string>
  <key>ProgramArguments</key>
  <array><string>/usr/bin/open</string><string>$path</string></array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
''';
  }

  /// Windows: offers the app and opens the screen where the person chooses;
  /// no program may choose for them. Linux: becomes the default player.
  ///
  /// [names] is what the system calls each kind of [files].
  Future<void> openMusicFiles([Map<String, String> names = const {}]) async {
    if (system == 'windows') {
      const classes = r'HKCU\Software\Classes';
      const capabilities = r'HKCU\Software\Music Time\Capabilities';
      Future<void> set(String key, String? name, String value) async {
        final result = await run('reg', [
          'add',
          key,
          if (name == null) '/ve' else ...['/v', name],
          '/t',
          'REG_SZ',
          '/d',
          value,
          '/f',
        ]);
        if (result.exitCode != 0) {
          throw ProcessException('reg', const [], 'refused', result.exitCode);
        }
      }

      await set(capabilities, 'ApplicationName', _name);
      await set(capabilities, 'ApplicationDescription', 'Music player');
      for (final (i, MapEntry(key: kind, value: extensions))
          in files.entries.indexed) {
        final id =
            'MusicTime.${kind == 'playlist' ? 'Playlist' : kind.toUpperCase()}';
        await set('$classes\\$id', null, names[kind] ?? kind.toUpperCase());
        await set(
          '$classes\\$id\\DefaultIcon',
          null,
          '"$executable",-${_firstIcon + i}',
        );
        await set(
          '$classes\\$id\\shell\\open\\command',
          null,
          '"$executable" "%1"',
        );
        for (final extension in extensions) {
          await set('$capabilities\\FileAssociations', '.$extension', id);
        }
      }
      // Whoever chose the app before 5.0.1 gave each kind its icon keeps it.
      final before = await run('reg', [
        'query',
        '$classes\\MusicTime.Audio\\shell\\open\\command',
      ]);
      if (before.exitCode == 0) {
        await set(
          '$classes\\MusicTime.Audio\\shell\\open\\command',
          null,
          '"$executable" "%1"',
        );
      }
      await set(
        r'HKCU\Software\RegisteredApplications',
        _name,
        r'Software\Music Time\Capabilities',
      );
      try {
        // The Explorer keeps the icons it has already drawn.
        await run('ie4uinit.exe', ['-show']);
      } catch (_) {
        // They change when the person signs in again.
      }
      await run('explorer.exe', [
        'ms-settings:defaultapps?registeredAppUser=Music%20Time',
      ]);
      return;
    }
    final result = await run('xdg-mime', ['default', _desktopId, ..._types]);
    if (result.exitCode != 0) {
      throw ProcessException('xdg-mime', const [], 'refused', result.exitCode);
    }
  }
}
