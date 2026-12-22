import 'package:flutter/widgets.dart';

import '../settings/app_settings.dart';

/// Text sizes chosen in Settings → Typography, as percentages of the design.
///
/// Every text of the app goes through the text scaler, so the choice reaches
/// all of them, including the ones with a fixed size in the layout. The size
/// of the text says its role: titles from 20, texts from 13.5, and secondary
/// information below that.
class TextSizes extends TextScaler {
  const TextSizes({
    this.base = TextScaler.noScaling,
    this.titles = 1,
    this.texts = 1,
    this.details = 1,
  });

  /// Preference → size of the design. Preferences keep points, as before.
  static const design = {
    'font_title': 22.0,
    'font_body': 14.0,
    'font_secondary': 12.0,
    'font_navigation': 14.0,
  };
  static const smallest = .8, largest = 1.5;

  static double factor(AppSettings settings, String key) =>
      (settings.visualNumber(key, design[key]!) / design[key]!)
          .clamp(smallest, largest)
          .toDouble();

  factory TextSizes.of(AppSettings settings, TextScaler base) => TextSizes(
    base: base is TextSizes ? base.base : base,
    titles: factor(settings, 'font_title'),
    texts: factor(settings, 'font_body'),
    details: factor(settings, 'font_secondary'),
  );

  /// Scaler of the system, for texts with a size setting of their own.
  static TextScaler system(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return scaler is TextSizes ? scaler.base : scaler;
  }

  final TextScaler base;
  final double titles, texts, details;

  @override
  double scale(double fontSize) => base.scale(
    fontSize *
        // Layouts ask for the scale of 1 to size rows and cards.
        (fontSize <= 4
            ? texts
            : fontSize >= 20
            ? titles
            : fontSize >= 13.5
            ? texts
            : details),
  );

  @override
  // The contract still asks for it; the scale is not linear.
  // ignore: deprecated_member_use
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      other is TextSizes &&
      other.base == base &&
      other.titles == titles &&
      other.texts == texts &&
      other.details == details;

  @override
  int get hashCode => Object.hash(base, titles, texts, details);
}
