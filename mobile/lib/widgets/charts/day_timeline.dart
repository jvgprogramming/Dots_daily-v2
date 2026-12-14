import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// A 24-hour track for today: the part of the day already gone is filled,
/// the daily reminder is pinned at its time, and a thin "now" line glides
/// along as time passes (the parent rebuilds it on its clock tick).
class DayTimeline extends StatelessWidget {
  final int reminderMinutes;
  final String reminderLabel;
  final DateTime now;
  final bool run;

  const DayTimeline({
    super.key,
    required this.reminderMinutes,
    required this.reminderLabel,
    required this.now,
    this.run = true,
  });

  static const _ticks = ['12a', '6a', '12p', '6p', '12a'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final nowFrac = (now.hour * 60 + now.minute) / (24 * 60);
    final remFrac = reminderMinutes / (24 * 60);

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        const trackTop = 34.0;
        const trackH = 12.0;

        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: run ? nowFrac : 0),
          duration: Motion.of(context, Motion.chart),
          curve: Curves.easeOutCubic,
          builder: (context, n, _) => SizedBox(
            height: 78,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Track.
                Positioned(
                  left: 0,
                  right: 0,
                  top: trackTop,
                  height: trackH,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.chartMuted.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                // Elapsed part of the day.
                Positioned(
                  left: 0,
                  top: trackTop,
                  height: trackH,
                  width: w * n,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [p.primaryTint, p.primary],
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                // Reminder pin + label.
                Positioned(
                  left: (w * remFrac - 40).clamp(0.0, w - 80),
                  top: 0,
                  width: 80,
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.brandAction,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.alarm_rounded,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                reminderLabel,
                                maxLines: 1,
                                overflow: TextOverflow.fade,
                                softWrap: false,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: (w * remFrac - 1).clamp(0.0, w - 2),
                  top: 22,
                  width: 2,
                  height: trackTop + trackH - 22,
                  child: ColoredBox(color: p.brandAction),
                ),
                // Now line.
                Positioned(
                  left: (w * n - 1).clamp(0.0, w - 2),
                  top: trackTop - 8,
                  width: 2,
                  height: trackH + 16,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.textPrimary,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
                // Hour ticks.
                Positioned(
                  left: 0,
                  right: 0,
                  top: trackTop + trackH + 8,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final t in _ticks)
                        Text(
                          t,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: p.textTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
