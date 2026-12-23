import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../persistence/library_store.dart';
import 'artwork_image.dart';
import 'artwork_placeholder.dart';
import 'bounded_artwork.dart';

class CatalogCoverCache {
  CatalogCoverCache(this.store);
  final LibraryStore store;
  final values = <String, Uint8List?>{};
  final pending = <String, Future<Uint8List?>>{};
  // Tracks of an album bring the same picture: keep one copy of it.
  final _shared = <ArtworkPrint, (Uint8List, int)>{};
  int bytes = 0, epoch = 0;

  /// What the cover of each track is, after the file itself left the memory:
  /// the image drawn from it may still be there.
  final prints = <String, ArtworkPrint>{};

  void _keep(String id, Uint8List? value) {
    _drop(id);
    if (value == null) {
      values[id] = null;
      return;
    }
    final print = prints[id] = artworkPrint(value);
    if (prints.length > 4000) prints.remove(prints.keys.first);
    final (picture, uses) = _shared[print] ?? (value, 0);
    if (uses == 0) bytes += picture.length;
    _shared[print] = (picture, uses + 1);
    values[id] = picture;
  }

  void _drop(String id) {
    final value = values.remove(id);
    if (value == null) return; // Unknown, or a track without cover.
    final print = artworkPrint(value);
    final uses = _shared[print]!.$2 - 1;
    if (uses > 0) {
      _shared[print] = (value, uses);
    } else {
      _shared.remove(print);
      bytes -= value.length;
    }
  }

  void clear() {
    epoch++;
    pending.clear();
    values.clear();
    prints.clear();
    _shared.clear();
    bytes = 0;
  }

  /// Cover already in memory, for the first frame of a card.
  Uint8List? peek(String id) => values[id];

  Future<Uint8List?> load(String id) {
    if (values.containsKey(id)) {
      final value = values.remove(id);
      values[id] = value;
      return Future.value(value);
    }
    final requestEpoch = epoch;
    return pending.putIfAbsent(
      id,
      () => store
          .trackCover(id)
          .then(
            (value) {
              if (requestEpoch != epoch) return value;
              pending.remove(id);
              _keep(id, value);
              final kept = values[id];
              while (values.length > 96 || bytes > 8 * 1024 * 1024) {
                _drop(values.keys.first);
              }
              return kept;
            },
            onError: (Object _) {
              if (requestEpoch == epoch) pending.remove(id);
              return null;
            },
          ),
    );
  }
}

class CatalogCoverScope extends InheritedWidget {
  const CatalogCoverScope({
    super.key,
    required this.cache,
    required this.revision,
    required super.child,
  });
  final CatalogCoverCache cache;
  final int revision;
  @override
  bool updateShouldNotify(CatalogCoverScope old) =>
      revision != old.revision || cache != old.cache;
}

class LazyCatalogCover extends StatefulWidget {
  const LazyCatalogCover({
    super.key,
    required this.id,
    required this.cache,
    required this.revision,
    required this.fallback,
  });
  final String id;
  final int revision;
  final CatalogCoverCache cache;
  final Widget fallback;
  @override
  State<LazyCatalogCover> createState() => _LazyCatalogCoverState();
}

class _LazyCatalogCoverState extends State<LazyCatalogCover> {
  late Future<Uint8List?> value = widget.cache.load(widget.id);
  @override
  void didUpdateWidget(LazyCatalogCover old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id ||
        old.revision != widget.revision ||
        old.cache != widget.cache) {
      value = widget.cache.load(widget.id);
    }
  }

  /// A cover seen a while ago is drawn at once, without an empty tile first.
  Widget? _kept() {
    final print = widget.cache.prints[widget.id];
    if (print == null) return null;
    return LayoutBuilder(
      builder: (context, box) {
        final image = ArtworkImage.kept(
          print,
          edge: BoundedArtwork.decodeEdge(
            box,
            MediaQuery.devicePixelRatioOf(context),
          ),
        );
        return image.drawn
            ? Image(
                image: image,
                fit: BoxFit.cover,
                width: box.hasBoundedWidth ? double.infinity : null,
                height: box.hasBoundedHeight ? double.infinity : null,
                errorBuilder: (_, _, _) => const SizedBox.expand(),
              )
            : PendingArtwork(fallback: widget.fallback);
      },
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: value,
    initialData: widget.cache.peek(widget.id),
    builder: (context, snapshot) => snapshot.data == null
        // A plain tile while the cover is read; the drawing only appears for
        // tracks without a picture.
        ? snapshot.connectionState == ConnectionState.done
              ? widget.fallback
              : _kept() ?? PendingArtwork(fallback: widget.fallback)
        : BoundedArtwork(
            snapshot.data!,
            errorBuilder: (_, __, ___) => widget.fallback,
          ),
  );
}
