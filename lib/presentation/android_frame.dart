import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Keeps the interface clear of the status bar, the notch and the navigation
/// bar, which Android draws over the application.
class AndroidFrame extends StatelessWidget {
  const AndroidFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: SafeArea(child: child),
      ),
    );
  }
}
