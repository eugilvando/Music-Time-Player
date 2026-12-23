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
  static const extensions = ['mp3', 'flac', 'm4a', 'ogg', 'opus', 'wav'];
  static const _types = [
    'audio/mpeg',
    'audio/flac',
    'audio/x-flac',
    'audio/mp4',
    'audio/x-m4a',
    'audio/ogg',
    'audio/opus',
    'audio/x-opus+ogg',
    'audio/wav',
    'audio/x-wav',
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
  Future<void> openMusicFiles() async {
    if (system == 'windows') {
      const id = r'HKCU\Software\Classes\MusicTime.Audio';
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

      await set(id, null, 'Music');
      await set('$id\\DefaultIcon', null, '"$executable",0');
      await set('$id\\shell\\open\\command', null, '"$executable" "%1"');
      await set(capabilities, 'ApplicationName', _name);
      await set(capabilities, 'ApplicationDescription', 'Music player');
      for (final extension in extensions) {
        await set(
          '$capabilities\\FileAssociations',
          '.$extension',
          'MusicTime.Audio',
        );
      }
      await set(
        r'HKCU\Software\RegisteredApplications',
        _name,
        r'Software\Music Time\Capabilities',
      );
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
