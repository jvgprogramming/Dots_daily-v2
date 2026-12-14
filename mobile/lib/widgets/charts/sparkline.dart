import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Line / area chart. The path draws itself left → right and the gradient
/// fill fades in once [run] is true. With [interactive], a finger (or cursor)
/// scrubs along the line and a tooltip follows it.
class Sparkline extends StatefulWidget {
  /// Values in [min]..[max].
  final List<double> values;
  final double min;
  final double max;
  final double height;
  final bool run;
  final bool interactive;
  final Color? color;

  /// Labels for the tooltip (one per value), e.g. week names.
  final List<String>? labels;

  /// Formats a value for the tooltip.
  final String Function(double value)? format;

  /// Draw on a primary-colored surface (white line).
  final bool onPrimary;

  const Sparkline({
    super.key,
    required this.values,
    this.min = 0,
    this.max = 1,
    this.height = 36,
    this.run = true,
    this.interactive = false,
    this.color,
    this.labels,
    this.format,
    this.onPrimary = false,
  });

  @override
  State<Sparkline> createState() => _SparklineState();
}

class _SparklineState extends State<Sparkline> {
  int? _scrub;

  void _scrubTo(Offset local, double width) {
    final n = widget.values.length;
    if (n < 2) return;
    final i = ((local.dx / width) * (n - 1)).round().clamp(0, n - 1);
    if (i != _scrub) setState(() => _scrub = i);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = widget.color ?? (widget.onPrimary ? Colors.white : p.primary);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.run ? 1 : 0),
      duration: Motion.of(context, Motion.chart),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => LayoutBuilder(
        builder: (context, c) {
          final painter = CustomPaint(
            size: Size(c.maxWidth, widget.height),
            painter: _SparkPainter(
              values: widget.values,
              min: widget.min,
              max: widget.max,
              progress: t,
              line: line,
              tooltipBg: widget.onPrimary ? Colors.white : p.textPrimary,
              tooltipFg: widget.onPrimary ? p.primaryStrong : p.card,
              scrub: _scrub,
              label: _scrub == null
                  ? null
                  : [
                      if (widget.labels != null &&
                          _scrub! < widget.labels!.length)
                        widget.labels![_scrub!],
                      (widget.format ?? (v) => v.toStringAsFixed(0))(
                        widget.values[_scrub!],
                      ),
                    ].join(' · '),
            ),
          );
          if (!widget.interactive) return painter;
          return MouseRegion(
            onHover: (e) => _scrubTo(e.localPosition, c.maxWidth),
            onExit: (_) => setState(() => _scrub = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => _scrubTo(d.localPosition, c.maxWidth),
              onPanUpdate: (d) => _scrubTo(d.localPosition, c.maxWidth),
              onPanEnd: (_) => setState(() => _scrub = null),
              onPanCancel: () => setState(() => _scrub = null),
              child: painter,
            ),
          );
        },
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> values;
  final double min;
  final double max;
  final double progress;
  final Color line;
  final Color tooltipBg;
  final Color tooltipFg;
  final int? scrub;
  final String? label;

  _SparkPainter({
    required this.values,
    required this.min,
    required this.max,
    required this.progress,
    required this.line,
    required this.tooltipBg,
    required this.tooltipFg,
    required this.scrub,
    required this.label,
  });

  Offset _point(int i, Size size) {
    final n = values.length;
    final range = (max - min) == 0 ? 1 : (max - min);
    final norm = ((values[i] - min) / range).clamp(0.0, 1.0);
    const pad = 4.0;
    return Offset(
      n == 1 ? size.width / 2 : size.width * i / (n - 1),
      pad + (size.height - pad * 2) * (1 - norm),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || progress <= 0) return;

    // Smooth path through the points (cubic through midpoints).
    final pts = [for (var i = 0; i < values.length; i++) _point(i, size)];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final prev = pts[i - 1];
      final cur = pts[i];
      final midX = (prev.dx + cur.dx) / 2;
      path.cubicTo(midX, prev.dy, midX, cur.dy, cur.dx, cur.dy);
    }

    // Area fill fades in over the second half of the draw-on.
    final fillT = ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
    if (fillT > 0) {
      final area = Path.from(path)
        ..lineTo(pts.last.dx, size.height)
        ..lineTo(pts.first.dx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            [
              line.withValues(alpha: 0.28 * fillT),
              line.withValues(alpha: 0),
            ],
          ),
      );
    }

    // Draw-on: only the first `progress` of the path's length.
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), stroke);
    }

    // End dot once fully drawn.
    if (progress >= 1 && scrub == null) {
      canvas.drawCircle(pts.last, 3.6, Paint()..color = line);
    }

    // Scrub: guide line, dot and tooltip.
    if (scrub != null && label != null) {
      final at = pts[scrub!];
      canvas.drawLine(
        Offset(at.dx, 0),
        Offset(at.dx, size.height),
        Paint()
          ..color = line.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(at, 5, Paint()..color = Colors.white);
      canvas.drawCircle(at, 3.4, Paint()..color = line);

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: tooltipFg,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = tp.width + 16;
      final h = tp.height + 8;
      final left =
          (at.dx - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
      final top = math.max(-h - 4, at.dy - h - 10);
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, w, h),
        const Radius.circular(AppRadius.pill),
      );
      canvas.drawRRect(r, Paint()..color = tooltipBg);
      tp.paint(canvas, Offset(left + 8, top + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) =>
      old.progress != progress ||
      old.scrub != scrub ||
      old.line != line ||
      !listEquals(old.values, values);
}
