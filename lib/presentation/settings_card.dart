import 'package:flutter/material.dart';

import 'design_tokens.dart';

abstract final class SettingsSpacing {
  static const sectionGap = 20.0;
  static const titleGap = 24.0;
  static const controlGap = 16.0;
  static double inset(double width) => width < 600 ? 20 : 32;
}

/// The name of a card of Settings.
TextStyle settingsTitle(BuildContext context) => TextStyle(
  fontFamily: MtDesign.headingFont,
  fontWeight: FontWeight.w700,
  fontSize: 25,
  height: 1.25,
  letterSpacing: -.4,
  color: Theme.of(context).colorScheme.onSurface,
);

/// Shared surface for settings sections, including embedded provider pages.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.padding = 20});
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) => Card(
      margin: const EdgeInsets.only(bottom: SettingsSpacing.sectionGap),
      elevation: 0,
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(size.maxWidth < 600 ? 26 : 36),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: padding == 20
            ? EdgeInsets.fromLTRB(
                SettingsSpacing.inset(size.maxWidth),
                size.maxWidth < 600 ? 20 : 28,
                SettingsSpacing.inset(size.maxWidth),
                size.maxWidth < 600 ? 18 : 24,
              )
            : EdgeInsets.all(padding),
        child: ListTileTheme(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          minVerticalPadding: 12,
          child: ExpansionTileTheme(
            data: const ExpansionTileThemeData(
              tilePadding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              childrenPadding: EdgeInsets.fromLTRB(20, 8, 20, 20),
              shape: Border(),
              collapsedShape: Border(),
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}

List<Widget> settingsSections(List<Widget> children) {
  final groups = <List<Widget>>[[]];
  for (final child in children) {
    if (child is Divider) {
      groups.add([]);
    } else {
      groups.last.add(child);
    }
  }
  return [
    for (final group in groups.where((group) => group.isNotEmpty))
      SettingsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: group,
        ),
      ),
  ];
}
