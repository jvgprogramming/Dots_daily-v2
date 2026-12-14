import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Widest the content column grows on tablets and desktops; beyond it the
/// page centers with wider side margins (360px phones → 1440px+ screens).
const double kMaxContentWidth = 640;

/// Side padding that keeps content in a centered column of at most
/// [kMaxContentWidth], never less than the 20px gutter. Pass the width the
/// page really has (from a LayoutBuilder); it falls back to the screen width.
double sideGutter(BuildContext context, {double? width}) {
  final w = width ?? MediaQuery.sizeOf(context).width;
  final centered = (w - kMaxContentWidth) / 2;
  return centered > AppSpace.gutter ? centered : AppSpace.gutter;
}

/// Standard padding for a scrolling page inside the tab shell: clears the
/// status bar on top and the floating nav bar (via the Scaffold's extended
/// bottom padding) at the bottom.
EdgeInsets pagePadding(BuildContext context, {double top = 12, double? width}) {
  final pad = MediaQuery.paddingOf(context);
  final side = sideGutter(context, width: width);
  return EdgeInsets.fromLTRB(side, pad.top + top, side, pad.bottom + 24);
}

/// A vertically scrolling page whose side gutters come from the width it is
/// actually given, so it centers correctly in split-screen and on tablets.
class PageScroll extends StatelessWidget {
  final List<Widget> children;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final double top;

  /// Extra bottom space (e.g. above a pinned CTA).
  final double? bottom;

  const PageScroll({
    super.key,
    required this.children,
    this.controller,
    this.physics,
    this.top = 12,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        var padding = pagePadding(context, top: top, width: c.maxWidth);
        if (bottom != null) padding = padding.copyWith(bottom: bottom);
        return ListView(
          controller: controller,
          physics: physics,
          padding: padding,
          children: children,
        );
      },
    );
  }
}
