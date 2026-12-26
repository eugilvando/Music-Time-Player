import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'design_tokens.dart';
import 'media_details_table.dart';

/// Draws the scroll bar of a page in the margin beside it, not over what the
/// page shows. It goes around the page with its margins, and the list inside
/// no longer draws its own.
class PageScrollbar extends StatefulWidget {
  const PageScrollbar({super.key, required this.child});
  final Widget child;

  static bool get _desktop => switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  @override
  State<PageScrollbar> createState() => _PageScrollbarState();
}

class _PageScrollbarState extends State<PageScrollbar> {
  final controller = _FollowedList();

  /// The list of the page is the one that takes most of its width: the
  /// letters at the side are a list too.
  bool follows(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    // A list that moves while the page is being measured has no size to read
    // yet, and nothing may change here. It tells its measures again after.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      return false;
    }
    final from = event.context;
    if (from == null || !from.mounted) return false;
    final page = context.findRenderObject(), list = from.findRenderObject();
    if (page is! RenderBox || list is! RenderBox) return false;
    if (!page.hasSize || !list.hasSize || list.size.width * 2 < page.size.width) {
      return false;
    }
    // A table scrolls inside its own panel, under its headings.
    if (from.findAncestorWidgetOfExactType<MediaDetailsTable>() != null) {
      return false;
    }
    final position = Scrollable.maybeOf(from)?.position;
    if (position == null) return false;
    controller.follow(position);
    return true;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!PageScrollbar._desktop) return widget.child;
    final media = MediaQuery.of(context);
    return MediaQuery(
      // Between the top bar and the player.
      data: media.copyWith(
        padding: EdgeInsets.only(
          top: TopInset.of(context),
          bottom: DockInset.of(context),
        ),
      ),
      child: Scrollbar(
        controller: controller,
        notificationPredicate: follows,
        child: MediaQuery(
          data: media,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Holds the position of a list that belongs to someone else.
class _FollowedList extends ScrollController {
  ScrollPosition? _followed;

  void follow(ScrollPosition position) {
    if (identical(position, _followed)) return;
    if (_followed case final old?) detach(old);
    _followed = position;
    attach(position);
  }

  bool get _alive => _followed?.context.notificationContext?.mounted ?? false;

  @override
  Iterable<ScrollPosition> get positions =>
      _alive ? super.positions : const [];
  @override
  bool get hasClients => _alive && super.hasClients;
}
