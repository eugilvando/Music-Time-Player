import 'package:flutter/rendering.dart';

/// Grid of covers with text below. The height follows the real width of the
/// column, so the cover area is always square and nothing is cropped.
class CoverGridDelegate extends SliverGridDelegateWithMaxCrossAxisExtent {
  const CoverGridDelegate({
    required super.maxCrossAxisExtent,
    required this.textExtent,
    super.mainAxisSpacing,
    super.crossAxisSpacing,
  });

  /// Room for the text under the cover.
  final double textExtent;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final base = super.getLayout(constraints) as SliverGridRegularTileLayout;
    final height = base.childCrossAxisExtent + textExtent;
    return SliverGridRegularTileLayout(
      crossAxisCount: base.crossAxisCount,
      mainAxisStride: height + mainAxisSpacing,
      crossAxisStride: base.crossAxisStride,
      childMainAxisExtent: height,
      childCrossAxisExtent: base.childCrossAxisExtent,
      reverseCrossAxis: base.reverseCrossAxis,
    );
  }

  @override
  bool shouldRelayout(CoverGridDelegate oldDelegate) =>
      oldDelegate.textExtent != textExtent || super.shouldRelayout(oldDelegate);
}
