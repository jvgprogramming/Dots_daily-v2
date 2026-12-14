import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';
import '../ui/buttons.dart';
import '../ui/editorial.dart';

/// Screen header: a top row (leading avatar/back button, trailing circular
/// icon buttons), then the editorial title, an optional eyebrow above it and
/// a supporting line under it.
///
///   [back]                          (⌕) (🔔)
///   EYEBROW
///   Light **Bold** (icon)
///   Supporting line
class PageHeader extends StatelessWidget {
  final String light;
  final String bold;
  final IconData? icon;
  final String? eyebrow;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  /// Shows a back button as [leading] (for screens deeper than one level).
  final bool showBack;

  const PageHeader({
    super.key,
    required this.light,
    required this.bold,
    this.icon,
    this.eyebrow,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.showBack = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lead = showBack
        ? CircleIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          )
        : leading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lead != null || actions.isNotEmpty) ...[
          FadeSlideIn(
            offset: 8,
            child: Row(
              children: [
                ?lead,
                const Spacer(),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  actions[i],
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md + 2),
        ],
        if (eyebrow != null) ...[
          FadeSlideIn(offset: 8, child: Eyebrow(eyebrow!)),
          const SizedBox(height: 6),
        ],
        EditorialTitle(light: light, bold: bold, icon: icon),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          FadeSlideIn(
            delay: const Duration(milliseconds: 220),
            offset: 8,
            child: Text(
              subtitle!,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
