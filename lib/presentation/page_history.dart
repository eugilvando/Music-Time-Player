import 'navigation.dart';

/// A page the person was on, and what was open in it.
typedef PageVisit = ({AppSection section, Object? place});

/// Where "back" goes: the button on the side of the mouse, Backspace, and
/// Alt with the left arrow.
class PageHistory {
  static const most = 50;
  final visits = <PageVisit>[];

  /// What is open in the page now, and how to open it again.
  Object? Function()? capture;
  void Function(Object? place)? restore;

  /// Goes back inside the page. With [force] it also leaves what was opened
  /// from another page, for when there is no page to return to.
  bool Function({required bool force})? inside;

  bool _held = false;

  void remember(AppSection section) {
    if (_held) {
      _held = false;
      return;
    }
    visits.add((section: section, place: capture?.call()));
    if (visits.length > most) visits.removeAt(0);
  }

  /// Keeps the page as it is now, before what comes next changes it.
  void hold(AppSection section) {
    _held = false;
    remember(section);
    _held = true;
  }

  void release() => _held = false;

  /// Calls [open] with the page to return to; false when there is none.
  bool back(void Function(PageVisit visit) open) {
    if (inside?.call(force: visits.isEmpty) ?? false) return true;
    if (visits.isEmpty) return false;
    open(visits.removeLast());
    return true;
  }
}
