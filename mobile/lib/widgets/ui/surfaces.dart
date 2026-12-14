import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Elevation levels: flat (no shadow), raised (cards) and floating (glass on
/// a hero, the nav bar). Shadows are soft, wide and low-opacity.
enum Elevation { flat, raised, floating }

/// Solid white card on the tinted backdrop — the default container.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Elevation elevation;
  final Color? color;
  final VoidCallback? onTap;
  final Color? borderColor;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.md + 2),
    this.radius = AppRadius.xxl,
    this.elevation = Elevation.raised,
    this.color,
    this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = BorderRadius.circular(radius);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? p.card,
        borderRadius: shape,
        border: Border.all(color: borderColor ?? p.borderLight),
        boxShadow: switch (elevation) {
          Elevation.flat => null,
          Elevation.raised => p.cardShadow,
          Elevation.floating => p.floatingShadow,
        },
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, borderRadius: shape, child: box),
    );
  }
}

/// Frosted glass: a backdrop blur behind a translucent fill, a thin light rim
/// and a soft highlight along the top edge. Used for cards that layer over a
/// hero visual and for the floating nav bar.
///
/// [tone] switches between light glass (on the tinted backdrop) and dark
/// glass (white-on-green, for cards sitting on a primary panel).
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final GlassTone tone;
  final double blur;
  final bool shadow;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.md),
    this.radius = AppRadius.xl,
    this.tone = GlassTone.light,
    this.blur = 18,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final onDark = tone == GlassTone.onPrimary;
    final shape = BorderRadius.circular(radius);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: shadow && !onDark ? p.floatingShadow : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: onDark
                    ? [
                        Colors.white.withValues(alpha: 0.20),
                        Colors.white.withValues(alpha: 0.10),
                      ]
                    : [p.glassHighlight, p.glassFill],
              ),
              border: Border.all(
                color: onDark
                    ? Colors.white.withValues(alpha: 0.24)
                    : p.glassBorder,
              ),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

enum GlassTone { light, onPrimary }

/// The highlighted "summary panel": one large block in the primary color.
class PrimaryPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const PrimaryPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.md + 2),
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.primary, p.brandAction],
        ),
        boxShadow: [
          BoxShadow(
            color: p.primaryStrong.withValues(alpha: 0.32),
            blurRadius: 36,
            spreadRadius: -14,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Stack(
          children: [
            // Soft light bloom in the corner for depth.
            Positioned(
              top: -70,
              right: -50,
              child: _Bloom(size: 200, alpha: 0.14),
            ),
            Positioned(
              bottom: -90,
              left: -60,
              child: _Bloom(size: 220, alpha: 0.07),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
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

/// A round icon tile: the icon in a soft circle.
class IconCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;
  final double? iconSize;

  const IconCircle({
    super.key,
    required this.icon,
    this.size = 40,
    this.color,
    this.background,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? p.primarySoft,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: iconSize ?? size * 0.5,
        color: color ?? p.primaryStrong,
      ),
    );
  }
}

/// Small rounded label with an optional leading icon — for statuses such as
/// "Soon", "Overdue", "Now". Always carries text so meaning never rests on
/// color alone, and pulses once when [label] changes.
class StatusChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final Color background;
  final bool dense;

  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.background,
    this.icon,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return PulseOnChange(
      trigger: label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 8 : 10,
          vertical: dense ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: dense ? 12 : 14, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: dense ? 10.5 : 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Section heading: an eyebrow label with an optional trailing action.
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const SectionHeader(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: AppSpace.xs + 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: p.textPrimary,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Tinted full-screen backdrop: a soft top wash plus two blurred brand-tint
/// orbs, behind every screen.
class PageBackdrop extends StatelessWidget {
  final Widget child;

  const PageBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.45, 1],
          colors: p.backdrop,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -120,
            right: -100,
            child: _Orb(size: 300, color: p.primaryTint, alpha: 0.55),
          ),
          Positioned(
            top: 220,
            left: -140,
            child: _Orb(size: 260, color: p.primarySoft, alpha: 0.9),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Orb extends StatelessWidget {
  final double size;
  final Color color;
  final double alpha;

  const _Orb({required this.size, required this.color, required this.alpha});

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
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}
