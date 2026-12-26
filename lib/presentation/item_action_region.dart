import 'package:flutter/material.dart';

/// Opens the same menu as the item's action button on secondary click.
class ItemActionRegion extends StatelessWidget {
  const ItemActionRegion({super.key, required this.child});
  final Widget child;

  static bool _show(Element region) {
    PopupMenuButtonState<dynamic>? menu;
    void visit(Element element) {
      if (menu != null) return;
      if (element is StatefulElement && element.state is PopupMenuButtonState) {
        menu = element.state as PopupMenuButtonState<dynamic>;
        return;
      }
      element.visitChildren(visit);
    }

    region.visitChildren(visit);
    menu?.showButtonMenu();
    return menu != null;
  }

  /// The menu of the item around [target], from the keyboard. False when
  /// there is none.
  static bool open(BuildContext target) {
    Element? region;
    target.visitAncestorElements((element) {
      if (element.widget is ItemActionRegion) region = element;
      return region == null;
    });
    return region != null && _show(region!);
  }

  @override
  Widget build(BuildContext context) => Builder(
    builder: (region) => GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (_) => _show(region as Element),
      child: child,
    ),
  );
}
