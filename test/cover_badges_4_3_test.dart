import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_time/domain/track.dart';
import 'package:music_time/library/local_metadata.dart' show albumKey;
import 'package:music_time/presentation/cover_stack.dart';
import 'package:music_time/presentation/design_tokens.dart';
import 'package:music_time/presentation/media_indicators.dart';
import 'package:music_time/presentation/now_playing_artwork.dart';

const track = Track(id: 't', title: 'Song', artist: 'Artist', album: 'Album');

void main() {
  for (final side in [44.0, 100.0, 180.0, 340.0]) {
    testWidgets('badges stay inside a cover of $side, clear of each other', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaIndicatorScope(
            favorites: const {},
            collections: {'album:${albumKey(track)}'},
            currentId: 't',
            currentTrack: track,
            playing: true,
            child: Center(
              child: SizedBox.square(
                dimension: side,
                child: CoverStack(
                  cover: const TrackCover(
                    track: track,
                    album: true,
                    offline: true,
                  ),
                  actions: [
                    for (final (corner, icon) in [
                      (Alignment.topLeft, Icons.play_arrow),
                      (Alignment.bottomRight, Icons.more_vert),
                    ])
                      (
                        corner,
                        IconButton(onPressed: () {}, icon: Icon(icon)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final cover = tester.getRect(find.byType(CoverStack));
      final badges = [
        for (final icon in [
          Icons.favorite,
          Icons.graphic_eq,
          Icons.offline_pin,
        ])
          tester.getRect(
            find.ancestor(
              of: find.byIcon(icon),
              matching: find.byType(CoverBadge),
            ),
          ),
      ];
      for (final (i, badge) in badges.indexed) {
        expect(cover.contains(badge.topLeft), isTrue);
        expect(cover.contains(badge.bottomRight), isTrue);
        for (final other in badges.skip(i + 1)) {
          expect(badge.overlaps(other), isFalse);
        }
      }
      if (side >= 180) {
        final play = tester.getRect(find.byIcon(Icons.play_arrow));
        final menu = tester.getRect(find.byIcon(Icons.more_vert));
        for (final badge in badges) {
          expect(badge.overlaps(play.inflate(8)), isFalse);
          expect(badge.overlaps(menu.inflate(8)), isFalse);
        }
      }
      if (side == 180) {
        // In one line with the button on the other corner.
        expect(
          badges.first.center.dy,
          closeTo(tester.getCenter(find.byIcon(Icons.play_arrow)).dy, 5),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long album name gets smaller instead of breaking', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 180,
            child: FittedTitle(
              'DECEMBERUNDERGROUND',
              maxLines: 2,
              minSize: 8,
              style: TextStyle(fontSize: 18),
            ),
          ),
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.style!.fontSize, lessThan(18));
    expect(tester.getSize(find.byType(Text)).height, lessThan(18 * 1.5));
  });
}
