import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Background for the sign-in and account-setup screens: the tinted page
/// with a deep-green hero across the top (curved bottom edge, soft light
/// blooms, and a heartbeat line that draws itself once). [child] scrolls
/// over it.
class AuthBackdrop extends StatelessWidget {
  final Widget child;

  /// Hero height as a share of the screen.
  final double heroFactor;

  const AuthBackdrop({super.key, required this.child, this.heroFactor = 0.44});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = MediaQuery.sizeOf(context);
    final heroH = (size.height * heroFactor).clamp(260.0, 420.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: p.backdrop,
          stops: const [0, 0.6, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroH,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(44),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: p.heroGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      top: -80,
                      right: -60,
                      child: _Bloom(size: 240, alpha: 0.16),
                    ),
                    const Positioned(
                      bottom: -90,
                      left: -70,
                      child: _Bloom(size: 220, alpha: 0.10),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: heroH * 0.52,
                      height: 56,
                      child: const EcgLine(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Bloom extends StatelessWidget {
  final double size;
  final double alpha;

  const _Bloom({required this.size, required this.alpha});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              Colors.white.withValues(alpha: alpha),
              Colors.white.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// A heartbeat trace that draws itself left → right once.
class EcgLine extends StatelessWidget {
  const EcgLine({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 1600)),
        curve: Curves.easeInOutCubic,
        builder: (context, t, _) =>
            CustomPaint(painter: _EcgPainter(t), size: Size.infinite),
      ),
    );
  }
}

class _EcgPainter extends CustomPainter {
  final double t;

  _EcgPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h * 0.6;
    final path = Path()..moveTo(0, mid);
    // Flat, small bump, sharp spike, dip, flat — twice across the width.
    for (final start in [0.06, 0.58]) {
      path
        ..lineTo(w * start, mid)
        ..lineTo(w * (start + 0.03), mid - h * 0.12)
        ..lineTo(w * (start + 0.06), mid)
        ..lineTo(w * (start + 0.09), mid)
        ..lineTo(w * (start + 0.115), h * 0.02)
        ..lineTo(w * (start + 0.145), h * 0.98)
        ..lineTo(w * (start + 0.17), mid)
        ..lineTo(w * (start + 0.21), mid - h * 0.14)
        ..lineTo(w * (start + 0.25), mid);
    }
    path.lineTo(w, mid);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.28);
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EcgPainter old) => old.t != t;
}

/// Large circular emblem (logo or step icon) with two soft concentric rings
/// that grow in once.
class AuthEmblem extends StatelessWidget {
  final Widget child;
  final double size;

  const AuthEmblem({super.key, required this.child, this.size = 104});

  @override
  Widget build(BuildContext context) {
    final outer = size * 1.62;
    return SizedBox.square(
      dimension: outer,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.7, end: 1),
        duration: Motion.of(context, const Duration(milliseconds: 900)),
        curve: Curves.easeOutCubic,
        builder: (context, s, _) => Stack(
          alignment: Alignment.center,
          children: [
            _ring(outer * s, 0.07),
            _ring(size * 1.3 * s, 0.12),
            Container(
              width: size,
              height: size,
              padding: EdgeInsets.all(size * 0.06),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipOval(child: child),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double d, double alpha) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha * 0.6),
          border: Border.all(color: Colors.white.withValues(alpha: alpha * 1.6)),
        ),
      );
}

/// Pill-shaped text-field decoration for the auth screens.
InputDecoration pillInput(
  BuildContext context, {
  required String label,
  String? hint,
  required IconData icon,
  Widget? suffix,
}) {
  final p = context.palette;
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: Icon(icon),
    ),
    suffixIcon: suffix == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: suffix,
          ),
    filled: true,
    fillColor: p.subtle,
    contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
    border: border(p.borderLight),
    enabledBorder: border(p.borderLight),
    focusedBorder: border(p.primary, 1.8),
    errorBorder: border(p.danger),
    focusedErrorBorder: border(p.danger, 1.8),
  );
}
