import '../domain/track.dart';
import 'catalog.dart';

/// A folder of a source, with the folders and the songs inside it. Songs are
/// places in the list the tree was made from.
class FolderNode {
  FolderNode(this.name, this.key);
  final String name;

  /// What tells it from the others of the same folder.
  final String key;
  List<FolderNode> folders = [];
  List<int> songs = [];

  /// Songs and folders in here and in everything below.
  int total = 0, inside = 0;

  /// The places of the songs of this folder and of the ones below, in the
  /// order of the screen: first the folders, then what is loose.
  Iterable<int> get all sync* {
    for (final folder in folders) {
      yield* folder.all;
    }
    yield* songs;
  }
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
        final node = FolderNode(name, key ?? name);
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
    final parts = _parts(track.sourcePath);
    var from = 0;
    if (parts.length > 1 && parts[0] == 'drive' && parts[1] == 'root:') {
      from = 2;
    } else if (parts.isNotEmpty && parts[0] == 'source') {
      from = 1;
    }
    for (final part in parts.skip(from)) {
      node = child(node, part);
    }
    return node;
  }

  final tracks = index.tracks;
  for (var i = 0; i < tracks.length; i++) {
    final track = tracks[i];
    if (track.libraryHidden) continue;
    final FolderNode node;
    if (track.localPath case final file?) {
      final at = _lastSeparator(file);
      final folder = at < 0 ? '' : file.substring(0, at);
      node = known['|$folder'] ??= local(folder);
    } else {
      node = known['${track.provider}|${track.account}|${track.sourcePath}'] ??=
          remote(track);
    }
    node.songs.add(i);
  }

  final result = <FolderSource>[];
  for (final entry in sources.values) {
    var top = entry.top;
    final lead = <String>[];
    while (top.songs.isEmpty && top.folders.length == 1) {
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
  for (final folder in node.folders) {
    _finish(folder, tracks);
    node.total += folder.total;
    node.inside += folder.inside + 1;
  }
  if (node.folders.length > 1) {
    final names = {for (final f in node.folders) f: sortKey(f.name)};
    node.folders.sort((a, b) {
      final by = names[a]!.compareTo(names[b]!);
      return by != 0 ? by : a.key.compareTo(b.key);
    });
  }
  if (node.songs.length > 1) {
    const none = 1 << 30;
    final names = {
      for (final i in node.songs)
        i: sortKey(
          fileNameOf(tracks[i]).isEmpty ? tracks[i].title : fileNameOf(tracks[i]),
        ),
    };
    node.songs.sort((a, b) {
      final x = tracks[a], y = tracks[b];
      final disc = (x.discNumber ?? 0).compareTo(y.discNumber ?? 0);
      if (disc != 0) return disc;
      final number = (x.trackNumber ?? none).compareTo(y.trackNumber ?? none);
      return number != 0 ? number : names[a]!.compareTo(names[b]!);
    });
  }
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
