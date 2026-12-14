import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Radial gauge for a percentage or a goal. The stroke sweeps from empty to
/// [value] (0–1) once [run] is true, and later animates between values
/// instead of jumping. Put the counted-up label in [center].
class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final bool run;
  final Widget? center;

  /// Ring colors; default to the brand gradient on a muted track.
  final Color? color;
  final Color? colorEnd;
  final Color? track;

  /// Draw a small white knob at the end of the arc.
  final bool knob;

  const ProgressRing({
    super.key,
    required this.value,
    this.size = 160,
    this.stroke = 14,
    this.run = true,
    this.center,
    this.color,
    this.colorEnd,
    this.track,
    this.knob = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: run ? value.clamp(0.0, 1.0) : 0),
      duration: Motion.of(context, Motion.chart),
      curve: Curves.easeOutCubic,
      child: center,
      builder: (context, v, child) => CustomPaint(
        painter: _RingPainter(
          value: v,
          stroke: stroke,
          start: color ?? p.primary,
          end: colorEnd ?? p.primaryStrong,
          track: track ?? p.chartMuted.withValues(alpha: 0.6),
          knob: knob,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final double stroke;
  final Color start;
  final Color end;
  final Color track;
  final bool knob;

  _RingPainter({
    required this.value,
    required this.stroke,
    required this.start,
    required this.end,
    required this.track,
    required this.knob,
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

    if (value <= 0) return;
    final sweep = 2 * math.pi * value;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [start, end, start],
          stops: const [0, 0.6, 1],
          transform: const GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );

    if (knob) {
      final angle = -math.pi / 2 + sweep;
      final at = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawCircle(
        at,
        stroke * 0.62,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(at, stroke * 0.5, Paint()..color = Colors.white);
      canvas.drawCircle(at, stroke * 0.22, Paint()..color = end);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value ||
      old.start != start ||
      old.end != end ||
      old.track != track ||
      old.stroke != stroke;
}
