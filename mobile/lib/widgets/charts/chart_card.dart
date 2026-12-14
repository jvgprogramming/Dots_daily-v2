import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';
import '../ui/surfaces.dart';

/// Shell every chart sits in: a title with its unit, a one-line text summary
/// of the key number (also what screen readers hear), and loading / empty
/// states. The chart itself is built only once the card scrolls into view,
/// with `visible` telling it when to draw on.
class ChartCard extends StatelessWidget {
  final String title;
  final String? unit;

  /// Plain-language key number, e.g. "11 of 14 days taken".
  final String summary;
  final Widget? trailing;
  final Widget Function(BuildContext context, bool visible) chart;
  final bool loading;
  final bool empty;
  final String emptyText;
  final Widget? emptyAction;
  final Widget? footer;

  const ChartCard({
    super.key,
    required this.title,
    required this.summary,
    required this.chart,
    this.unit,
    this.trailing,
    this.loading = false,
    this.empty = false,
    this.emptyText = 'Nothing to show yet.',
    this.emptyAction,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SurfaceCard(
      radius: AppRadius.card,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: title),
                          if (unit != null)
                            TextSpan(
                              text: '  ·  $unit',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: p.textTertiary,
                              ),
                            ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: Motion.fast,
                      child: Text(
                        loading ? 'Loading…' : summary,
                        key: ValueKey(loading ? '-' : summary),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.medium),
            child: loading
                ? const Skeleton(
                    key: ValueKey('loading'),
                    height: 96,
                    radius: AppRadius.lg,
                  )
                : empty
                    ? _EmptyChart(
                        key: const ValueKey('empty'),
                        text: emptyText,
                        action: emptyAction,
                      )
                    : Semantics(
                        key: const ValueKey('chart'),
                        label: '$title: $summary',
                        excludeSemantics: true,
                        child: RevealOnView(builder: chart),
                      ),
          ),
          if (footer != null) ...[const SizedBox(height: 14), footer!],
        ],
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  final String text;
  final Widget? action;

  const _EmptyChart({super.key, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: p.subtle,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: p.borderLight),
      ),
      child: Column(
        children: [
          Icon(Icons.insights_rounded, color: p.textMuted, size: 28),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.4, color: p.textSecondary),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

/// Shimmering placeholder block for loading states.
class Skeleton extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;

  const Skeleton({
    super.key,
    this.width,
    required this.height,
    this.radius = AppRadius.md,
  });

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final x = -1.5 + 3 * _c.value;
        return Container(
          width: widget.width ?? double.infinity,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: [p.subtle, p.primarySoft, p.subtle],
            ),
          ),
        );
      },
    );
  }
}
