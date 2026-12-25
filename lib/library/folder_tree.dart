import 'dart:convert';

import '../domain/track.dart';
import 'catalog.dart';

/// A folder of a source, with the folders and the songs inside it. Songs are
/// places in the list the tree was made from.
class FolderNode {
  FolderNode(this.name, this.key, [this.path = '']);
  final String name;

  /// From the start of the source, whatever the page shows above it.
  final String path;

  /// What tells it from the others of the same folder.
  final String key;
  List<FolderNode> folders = [];
  List<int> songs = [];

  /// Songs of this folder that are hidden from the library.
  List<int> veiled = [];

  /// Songs and folders in here and in everything below, without the hidden
  /// ones, and how many songs are hidden.
  int total = 0, inside = 0, hidden = 0;

  /// All that is in here is hidden from the library.
  bool get isHidden => total == 0 && hidden > 0;

  /// The places of the songs of this folder and of the ones below, in the
  /// order of the screen: first the folders, then what is loose.
  Iterable<int> get all sync* {
    for (final folder in folders) {
      yield* folder.all;
    }
    yield* songs;
  }

  /// The hidden songs of this folder and of the ones below.
  Iterable<int> get allHidden sync* {
    for (final folder in folders) {
      yield* folder.allHidden;
    }
    yield* veiled;
  }
}

/// Folders the person hid: what arrives in them later is hidden too. By the
/// name of [folderId]; the nearest one above a song decides, and one that
/// shows again inside a hidden one is kept as such.
typedef HiddenFolders = Map<String, ({bool hide, DateTime since})>;

String folderId(FolderSource source, FolderNode node) =>
    '${source.provider}|${source.account}|${node.path}';

HiddenFolders readHiddenFolders(String text) {
  final result = <String, ({bool hide, DateTime since})>{};
  try {
    for (final MapEntry(:key, :value) in (jsonDecode(text) as Map).entries) {
      final [hide as bool, since as String] = value as List;
      result[key as String] = (hide: hide, since: DateTime.parse(since));
    }
  } catch (_) {
    // Without a list nothing is hidden by itself.
  }
  return result;
}

String writeHiddenFolders(HiddenFolders rules) => jsonEncode({
  for (final MapEntry(:key, :value) in rules.entries)
    key: [value.hide, value.since.toUtc().toIso8601String()],
});

bool _above(String folder, String id) =>
    folder == id || id.startsWith(folder.endsWith('|') ? folder : '$folder/');

/// [rules] after hiding or showing [id] now.
HiddenFolders withFolder(
  HiddenFolders rules,
  String id, {
  required bool hide,
  required DateTime now,
}) {
  final result = {
    for (final MapEntry(:key, :value) in rules.entries)
      if (!_above(id, key)) key: value,
  };
  final inside = result.entries.any((e) => e.value.hide && _above(e.key, id));
  if (hide || inside) result[id] = (hide: hide, since: now);
  return result;
}

/// Songs that arrived in a hidden folder after it was hidden.
List<String> arrivedHidden(List<Track> tracks, HiddenFolders rules) {
  if (!rules.values.any((rule) => rule.hide)) return const [];
  final known = <String, ({bool hide, DateTime since})?>{};
  return [
    for (final track in tracks)
      if (!track.libraryHidden)
        if (known.putIfAbsent(_placeOf(track), () {
              final id = _placeOf(track);
              ({bool hide, DateTime since})? best;
              var length = -1;
              for (final MapEntry(:key, :value) in rules.entries) {
                if (_above(key, id) && key.length > length) {
                  best = value;
                  length = key.length;
                }
              }
              return best;
            })
            case final rule? when rule.hide)
          if (track.addedAt?.isAfter(rule.since) ?? false) track.id,
  ];
}

/// [folderId] of the folder where [track] is.
String _placeOf(Track track) {
  if (track.localPath case final file?) {
    final at = _lastSeparator(file);
    return 'local||${_parts(at < 0 ? '' : file.substring(0, at)).join('/')}';
  }
  return '${track.provider}|${track.account}|${_remoteParts(track).join('/')}';
}

/// Without the names each service puts in front of its folders.
List<String> _remoteParts(Track track) {
  final parts = _parts(track.sourcePath);
  if (parts.length > 1 && parts[0] == 'drive' && parts[1] == 'root:') {
    return parts.sublist(2);
  }
  return parts.isNotEmpty && parts[0] == 'source' ? parts.sublist(1) : parts;
}

/// Where the folders come from: this computer, files added one by one, or an
/// account of a service.
class FolderSource {
  FolderSource(this.provider, this.account, this.top, this.lead);
  final String provider, account;
  final FolderNode top;

  /// Folders above [top] that hold nothing else.
  final List<String> lead;

  String get key => '$provider|$account';

  /// Files added one by one, without the folder they are in.
  static const files = 'files';
}

/// The name of the file of [track], as it is in its folder.
String fileNameOf(Track track) {
  if (track.localPath case final file?) {
    final at = _lastSeparator(file);
    return at < 0 ? file : file.substring(at + 1);
  }
  return track.fileName;
}

bool _windows(String value) =>
    value.length > 1 && value.codeUnitAt(1) == 0x3a || value.startsWith(r'\\');

int _lastSeparator(String value) {
  final slash = value.lastIndexOf('/');
  if (!_windows(value)) return slash;
  final back = value.lastIndexOf(r'\');
  return back > slash ? back : slash;
}

List<String> _parts(String value) => [
  for (final part in value.split(_windows(value) ? RegExp(r'[\\/]') : '/'))
    if (part.isNotEmpty && part != '.') part,
];

/// The folders of the library, from the path each song already has: nothing
/// is read from the disk or from the clouds. [roots] are the folders of this
/// computer that are sources.
List<FolderSource> foldersOf(CatalogIndex index, List<String> roots) {
  final sources = <String, FolderSource>{};
  final known = <String, FolderNode>{};
  final children = Map<FolderNode, Map<String, FolderNode>>.identity();
  FolderNode child(FolderNode from, String name, [String? key]) =>
      (children[from] ??= {}).putIfAbsent(key ?? name, () {
        final node = FolderNode(
          name,
          key ?? name,
          key != null
              ? _parts(key).join('/')
              : from.path.isEmpty
              ? name
              : '${from.path}/$name',
        );
        from.folders.add(node);
        return node;
      });
  FolderSource source(String provider, String account) => sources.putIfAbsent(
    '$provider|$account',
    () => FolderSource(provider, account, FolderNode('', ''), []),
  );
  final longest = [...roots]..sort((a, b) => b.length.compareTo(a.length));
  final rootNames = <String, String>{};
  for (final root in roots) {
    final parts = _parts(root);
    final name = parts.isEmpty ? root : parts.last;
    final twin = roots.any(
      (other) => other != root && _parts(other).lastOrNull == name,
    );
    // Two sources called "Music": each one with its whole path.
    rootNames[root] = twin ? root : name;
  }

  FolderNode local(String folder) {
    for (final root in longest) {
      final base = root.endsWith('/') || root.endsWith(r'\')
          ? root.substring(0, root.length - 1)
          : root;
      if (folder != root && folder != base) {
        if (!folder.startsWith(base) || folder.length <= base.length) continue;
        final next = folder.codeUnitAt(base.length);
        if (next != 0x2f && next != 0x5c) continue;
      }
      var node = source('local', '').top;
      if (roots.length == 1) {
        for (final part in _parts(root)) {
          node = child(node, part);
        }
      } else {
        node = child(node, rootNames[root]!, root);
      }
      if (folder.length > base.length) {
        for (final part in _parts(
          _windows(root)
              ? folder.substring(base.length).replaceAll(r'\', '/')
              : folder.substring(base.length),
        )) {
          node = child(node, part);
        }
      }
      return node;
    }
    return source(FolderSource.files, '').top;
  }

  FolderNode remote(Track track) {
    var node = source(track.provider, track.account).top;
    for (final part in _remoteParts(track)) {
      node = child(node, part);
    }
    return node;
  }

  final tracks = index.tracks;
  for (var i = 0; i < tracks.length; i++) {
    final track = tracks[i];
    final FolderNode node;
    if (track.localPath case final file?) {
      final at = _lastSeparator(file);
      final folder = at < 0 ? '' : file.substring(0, at);
      node = known['|$folder'] ??= local(folder);
    } else {
      node = known['${track.provider}|${track.account}|${track.sourcePath}'] ??=
          remote(track);
    }
    (track.libraryHidden ? node.veiled : node.songs).add(i);
  }

  final result = <FolderSource>[];
  for (final entry in sources.values) {
    var top = entry.top;
    final lead = <String>[];
    while (top.songs.isEmpty &&
        top.veiled.isEmpty &&
        top.folders.length == 1) {
      top = top.folders.single;
      lead.add(top.name);
    }
    _finish(top, tracks);
    result.add(FolderSource(entry.provider, entry.account, top, lead));
  }
  // The biggest first; what was added one by one closes the page.
  result.sort((a, b) {
    final loose = (a.provider == FolderSource.files ? 1 : 0).compareTo(
      b.provider == FolderSource.files ? 1 : 0,
    );
    return loose != 0 ? loose : b.top.total.compareTo(a.top.total);
  });
  return result;
}

void _finish(FolderNode node, List<Track> tracks) {
  node.total = node.songs.length;
  node.hidden = node.veiled.length;
  for (final folder in node.folders) {
    _finish(folder, tracks);
    node.total += folder.total;
    node.hidden += folder.hidden;
    if (!folder.isHidden) node.inside += folder.inside + 1;
  }
  if (node.folders.length > 1) {
    final names = {for (final f in node.folders) f: sortKey(f.name)};
    node.folders.sort((a, b) {
      final by = names[a]!.compareTo(names[b]!);
      return by != 0 ? by : a.key.compareTo(b.key);
    });
  }
  for (final list in [node.songs, node.veiled]) {
    if (list.length < 2) continue;
    const none = 1 << 30;
    final names = {
      for (final i in list)
        i: sortKey(
          fileNameOf(tracks[i]).isEmpty ? tracks[i].title : fileNameOf(tracks[i]),
        ),
    };
    list.sort((a, b) {
      final x = tracks[a], y = tracks[b];
      final disc = (x.discNumber ?? 0).compareTo(y.discNumber ?? 0);
      if (disc != 0) return disc;
      final number = (x.trackNumber ?? none).compareTo(y.trackNumber ?? none);
      return number != 0 ? number : names[a]!.compareTo(names[b]!);
    });
  }
}

/// The folders that are hidden whole, each one without the ones inside it.
List<(FolderSource, List<FolderNode>)> hiddenFolders(
  List<FolderSource> sources,
) {
  final found = <(FolderSource, List<FolderNode>)>[];
  void look(FolderSource source, FolderNode node, List<FolderNode> way) {
    if (node.isHidden) {
      found.add((source, way));
      return;
    }
    if (node.hidden == 0) return;
    for (final folder in node.folders) {
      look(source, folder, [...way, folder]);
    }
  }

  for (final source in sources) {
    look(source, source.top, const []);
  }
  return found;
}

/// Folders of [sources] whose name has [text], with the way to each one.
List<(FolderSource, List<FolderNode>)> findFolders(
  List<FolderSource> sources,
  String text, {
  int limit = 60,
}) {
  final wanted = searchKey(text.trim());
  if (wanted.isEmpty) return const [];
  final found = <(FolderSource, List<FolderNode>)>[];
  for (final source in sources) {
    // Level by level: what is nearer to the top comes first.
    var level = [(source.top, const <FolderNode>[])];
    while (level.isNotEmpty) {
      final next = <(FolderNode, List<FolderNode>)>[];
      for (final (node, way) in level) {
        for (final folder in node.folders) {
          final path = [...way, folder];
          if (searchKey(folder.name).contains(wanted)) {
            found.add((source, path));
          }
          next.add((folder, path));
        }
      }
      level = next;
    }
  }
  // Names that start with it before the ones that only have it.
  int rank((FolderSource, List<FolderNode>) item) =>
      searchKey(item.$2.last.name).startsWith(wanted) ? 0 : 1;
  final order = {for (final (i, item) in found.indexed) item: i};
  found.sort((a, b) {
    final by = rank(a).compareTo(rank(b));
    return by != 0 ? by : order[a]!.compareTo(order[b]!);
  });
  return found.take(limit).toList();
}
