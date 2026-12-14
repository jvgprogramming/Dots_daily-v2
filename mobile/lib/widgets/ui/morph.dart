import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Shared-element morph: a card that expands into its detail screen.
///
/// Put a [MorphHero] with the same [tag] on both screens. During the flight
/// the shape morphs between the two (size, corner radius and color), while
/// the destination's content fades in once it has landed. With reduced
/// motion it renders the child as-is and the route simply cross-fades.
class MorphHero extends StatelessWidget {
  final Object tag;
  final Color color;
  final double radius;
  final Widget child;

  const MorphHero({
    super.key,
    required this.tag,
    required this.color,
    required this.radius,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return Hero(
      tag: tag,
      flightShuttleBuilder: _shuttle,
      child: _MorphSurface(color: color, radius: radius, child: child),
    );
  }

  static Widget _shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final from = (fromContext.widget as Hero).child as _MorphSurface;
    final to = (toContext.widget as Hero).child as _MorphSurface;
    // On pop the route animation runs 1 → 0, so swap the ends.
    final (a, b) = direction == HeroFlightDirection.push ? (from, to) : (to, from);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = Curves.easeInOutCubic.transform(animation.value);
        return Material(
          color: Color.lerp(a.color, b.color, t),
          borderRadius: BorderRadius.circular(
            a.radius + (b.radius - a.radius) * t,
          ),
          elevation: 0,
        );
      },
    );
  }
}

class _MorphSurface extends StatelessWidget {
  final Color color;
  final double radius;
  final Widget child;

  const _MorphSurface({
    required this.color,
    required this.radius,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: child,
    );
  }
}

/// A fade route timed for [MorphHero] flights.
Route<T> morphRoute<T>(BuildContext context, WidgetBuilder builder) {
  final reduced = Motion.reduced(context);
  return PageRouteBuilder<T>(
    transitionDuration: reduced ? Motion.medium : Motion.morph,
    reverseTransitionDuration: reduced ? Motion.fast : Motion.medium,
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: const Interval(0.25, 1, curve: Curves.easeOut),
      ),
      child: child,
    ),
  );
}

/// One metric on the primary summary panel: an icon in a circle, a label, a
/// small tag ("Now"), and a large value with its unit. Tapping it morphs
/// into its detail screen when [heroTag] is set.
class MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tag;

  /// The value text; supply [count] instead to count up from 0.
  final String? value;
  final num? count;
  final String unit;
  final bool run;
  final VoidCallback? onTap;
  final Object? heroTag;
  final Widget? footer;

  const MetricTile({
    super.key,
    required this.icon,
    required this.label,
    this.tag = 'Now',
    this.value,
    this.count,
    this.unit = '',
    this.run = true,
    this.onTap,
    this.heroTag,
    this.footer,
  }) : assert(value != null || count != null);

  /// What the tile morphs from: a white glass on the primary panel.
  static Color surfaceColor(AppPalette p) =>
      Color.alphaBlend(Colors.white.withValues(alpha: 0.16), p.primary);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final valueStyle = AppType.metric(Colors.white, size: 24);

    final body = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: p.primaryStrong),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (count != null)
                  CountUp(value: count!, run: run, style: valueStyle)
                else
                  Text(value!, style: valueStyle),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    unit,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (footer != null) ...[const SizedBox(height: 8), footer!],
        ],
      ),
    );

    final tappable = Semantics(
      button: onTap != null,
      child: PressableScale(
        enabled: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: body,
          ),
        ),
      ),
    );

    if (heroTag == null) return tappable;
    return MorphHero(
      tag: heroTag!,
      color: surfaceColor(p),
      radius: AppRadius.xl,
      child: tappable,
    );
  }
}
