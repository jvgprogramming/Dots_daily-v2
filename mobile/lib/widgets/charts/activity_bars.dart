import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// One bar of an [ActivityBars] chart.
class BarDatum {
  /// Height as a share of the chart (0–1).
  final double value;

  /// Bar color; null uses the muted tint.
  final Color? color;

  /// Short label under the bar (e.g. "M"), or null.
  final String? label;

  /// Small icon drawn above the bar, so a status never rests on color alone.
  final IconData? marker;

  const BarDatum(this.value, {this.color, this.label, this.marker});
}

/// Bar / equalizer chart. Bars grow from the baseline with a 40ms stagger the
/// first time [run] turns true; afterwards a data refresh animates each bar
/// from its old height to the new one. The [highlight] bar is drawn in the
/// primary color, the rest in muted tints (unless they carry their own color).
class ActivityBars extends StatefulWidget {
  final List<BarDatum> bars;
  final int? highlight;
  final double height;
  final bool run;
  final double maxBarWidth;

  /// Light bars for a primary-colored surface.
  final bool onPrimary;

  const ActivityBars({
    super.key,
    required this.bars,
    this.highlight,
    this.height = 120,
    this.run = true,
    this.maxBarWidth = 14,
    this.onPrimary = false,
  });

  @override
  State<ActivityBars> createState() => _ActivityBarsState();
}

class _ActivityBarsState extends State<ActivityBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  List<double> _from = const [];
  List<double> _to = const [];
  bool _staggered = false;

  @override
  void initState() {
    super.initState();
    _to = _targets();
    _from = List.filled(_to.length, 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (widget.run && !_c.isAnimating && _c.value == 0) {
      _start(staggered: true);
    }
  }

  List<double> _targets() => [
        for (final b in widget.bars) widget.run ? b.value.clamp(0.0, 1.0) : 0.0,
      ];

  void _start({required bool staggered}) {
    _staggered = staggered;
    final extra = staggered ? Motion.barStagger * widget.bars.length : Duration.zero;
    _c.duration = const Duration(milliseconds: 650) + extra;
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant ActivityBars old) {
    super.didUpdateWidget(old);
    final next = _targets();
    if (listEquals(next, _to)) return;
    // Animate from wherever the bars are now to the new values.
    final now = [for (var i = 0; i < next.length; i++) _valueAt(i)];
    _from = now;
    _to = next;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _start(staggered: !old.run && widget.run);
    }
  }

  double _valueAt(int i) {
    if (i >= _to.length) return 0;
    final from = i < _from.length ? _from[i] : 0.0;
    return from + (_to[i] - from) * _barT(i);
  }

  double _barT(int i) {
    final total = _c.duration?.inMilliseconds ?? 1;
    if (!_staggered || total == 0) {
      return Curves.easeOutCubic.transform(_c.value);
    }
    final start = Motion.barStagger.inMilliseconds * i / total;
    final span = 650 / total;
    final local = ((_c.value - start) / span).clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(local).clamp(0.0, 1.08);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasLabels = widget.bars.any((b) => b.label != null);
    final muted = widget.onPrimary
        ? Colors.white.withValues(alpha: 0.28)
        : p.chartMuted;
    final strong = widget.onPrimary ? Colors.white : p.primary;
    final labelColor = widget.onPrimary
        ? Colors.white.withValues(alpha: 0.8)
        : p.textTertiary;

    return LayoutBuilder(
      builder: (context, c) {
        final n = widget.bars.length;
        if (n == 0) return SizedBox(height: widget.height);
        final slot = c.maxWidth / n;
        final barW = (slot * 0.56).clamp(3.0, widget.maxBarWidth);
        // Room for marker icons, and 8% headroom for the spring overshoot,
        // so a full bar never overflows the chart.
        final markerSpace =
            widget.bars.any((b) => b.marker != null) ? 14.0 : 0.0;
        final barMax = (widget.height - markerSpace) / 1.08;
        final stub = barW * 0.6;
        double barHeight(int i) =>
            stub + (barMax - stub) * _valueAt(i).clamp(0.0, 1.08);

        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < n; i++)
                SizedBox(
                  width: slot,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: widget.height,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (widget.bars[i].marker != null)
                              Opacity(
                                opacity: _barT(i).clamp(0.0, 1.0),
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Icon(
                                    widget.bars[i].marker,
                                    size: 11,
                                    color: widget.bars[i].color ?? labelColor,
                                  ),
                                ),
                              ),
                            Container(
                              width: barW,
                              // At least a stub, so an empty day is visible.
                              height: barHeight(i),
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                color: i == widget.highlight
                                    ? strong
                                    : widget.bars[i].color ?? muted,
                                boxShadow: i == widget.highlight &&
                                        !widget.onPrimary
                                    ? [
                                        BoxShadow(
                                          color:
                                              p.primary.withValues(alpha: 0.35),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hasLabels) ...[
                        const SizedBox(height: 6),
                        Text(
                          widget.bars[i].label ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: i == widget.highlight
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: i == widget.highlight
                                ? (widget.onPrimary ? Colors.white : p.primaryStrong)
                                : labelColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
