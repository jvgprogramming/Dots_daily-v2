import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';

class DonutSegment {
  final String label;
  final double value;
  final Color color;

  const DonutSegment(this.label, this.value, this.color);
}

/// Segmented ring for a category breakdown. Segments sweep in once [run] is
/// true; tapping a segment calls [onSelect] with its index (tap it again to
/// clear) and that segment thickens.
class DonutChart extends StatelessWidget {
  final List<DonutSegment> segments;
  final int? selected;
  final ValueChanged<int?>? onSelect;
  final double size;
  final double stroke;
  final bool run;
  final Widget? center;
  final Color? track;

  const DonutChart({
    super.key,
    required this.segments,
    this.selected,
    this.onSelect,
    this.size = 140,
    this.stroke = 16,
    this.run = true,
    this.center,
    this.track,
  });

  double get _total => segments.fold(0, (sum, s) => sum + s.value);

  int? _hit(Offset local) {
    final c = Offset(size / 2, size / 2);
    final v = local - c;
    final r = v.distance;
    final radius = (size - stroke) / 2;
    if (r < radius - stroke || r > radius + stroke) return null;
    // Angle from 12 o'clock, clockwise, 0..2π.
    var a = math.atan2(v.dy, v.dx) + math.pi / 2;
    if (a < 0) a += 2 * math.pi;
    final total = _total;
    if (total <= 0) return null;
    var acc = 0.0;
    for (var i = 0; i < segments.length; i++) {
      acc += segments[i].value / total * 2 * math.pi;
      if (a <= acc) return segments[i].value > 0 ? i : null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final chart = TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: run ? 1 : 0),
      duration: Motion.of(context, Motion.chart),
      curve: Curves.easeOutCubic,
      child: center,
      builder: (context, t, child) => TweenAnimationBuilder<double>(
        // Animates the selected segment's extra thickness.
        tween: Tween(end: selected == null ? 0 : 1),
        duration: Motion.of(context, Motion.medium),
        curve: Motion.spring,
        builder: (context, s, _) => CustomPaint(
          painter: _DonutPainter(
            segments: segments,
            progress: t,
            stroke: stroke,
            selected: selected,
            selectT: s,
            track: track ?? Colors.black.withValues(alpha: 0.06),
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(child: child),
          ),
        ),
      ),
    );

    if (onSelect == null) return chart;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) {
        final i = _hit(d.localPosition);
        onSelect!(i == null || i == selected ? null : i);
      },
      child: chart,
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<DonutSegment> segments;
  final double progress;
  final double stroke;
  final int? selected;
  final double selectT;
  final Color track;

  _DonutPainter({
    required this.segments,
    required this.progress,
    required this.stroke,
    required this.selected,
    required this.selectT,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );

    final total = segments.fold<double>(0, (s, e) => s + e.value);
    if (total <= 0 || progress <= 0) return;

    final nonZero = segments.where((s) => s.value > 0).length;
    final gap = nonZero > 1 ? 0.05 : 0.0;
    var start = -math.pi / 2;
    final sweepAll = 2 * math.pi * progress;

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.value <= 0) continue;
      final full = seg.value / total * 2 * math.pi;
      final drawn = math.min(full, math.max(0.0, sweepAll - (start + math.pi / 2)));
      if (drawn > gap) {
        final isSel = i == selected;
        final dim = selected != null && !isSel;
        canvas.drawArc(
          rect,
          start + gap / 2,
          drawn - gap,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.butt
            ..strokeWidth = stroke + (isSel ? 8 * selectT : 0)
            ..color = dim
                ? seg.color.withValues(alpha: 1 - 0.55 * selectT)
                : seg.color,
        );
      }
      start += full;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.selectT != selectT ||
      old.segments != segments;
}
