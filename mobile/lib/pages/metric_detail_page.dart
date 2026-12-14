import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/layout/page_header.dart';
import '../widgets/layout/responsive.dart';
import '../widgets/motion.dart';
import '../widgets/ui/buttons.dart';
import '../widgets/ui/morph.dart';
import '../widgets/ui/surfaces.dart';

/// Full-screen detail for one metric. The tile it was opened from morphs
/// (shared element via [heroTag]) into the large card at the top, whose
/// chart then draws on; one primary action sits at the bottom.
///
/// Presentation only: [hero] and [body] read live data from the providers,
/// so the screen stays in sync if a refresh lands while it is open.
class MetricDetailPage extends StatelessWidget {
  final Object heroTag;
  final String light;
  final String bold;
  final IconData icon;
  final String? subtitle;
  final WidgetBuilder hero;
  final WidgetBuilder? body;
  final String ctaLabel;
  final IconData ctaIcon;

  /// Runs after the page closes (e.g. switch to the Calendar tab). Null just
  /// closes the page.
  final VoidCallback? onCta;

  const MetricDetailPage({
    super.key,
    required this.heroTag,
    required this.light,
    required this.bold,
    required this.icon,
    required this.hero,
    this.subtitle,
    this.body,
    this.ctaLabel = 'Done',
    this.ctaIcon = Icons.check_rounded,
    this.onCta,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.background,
      body: LayoutBuilder(
        builder: (context, c) {
          final pad = pagePadding(context, width: c.maxWidth);
          final side = sideGutter(context, width: c.maxWidth);
          return PageBackdrop(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: pad.copyWith(bottom: 24),
                    children: [
                      PageHeader(
                        showBack: true,
                        light: light,
                        bold: bold,
                        icon: icon,
                        subtitle: subtitle,
                      ),
                      const SizedBox(height: AppSpace.lg),
                      MorphHero(
                        tag: heroTag,
                        color: p.card,
                        radius: AppRadius.card,
                        child: SurfaceCard(
                          radius: AppRadius.card,
                          elevation: Elevation.floating,
                          padding: const EdgeInsets.all(20),
                          child: FadeSlideIn(
                            delay: const Duration(milliseconds: 220),
                            offset: 10,
                            child: hero(context),
                          ),
                        ),
                      ),
                      if (body != null) ...[
                        const SizedBox(height: AppSpace.md),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 320),
                          child: body!(context),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    8,
                    side,
                    MediaQuery.paddingOf(context).bottom + 16,
                  ),
                  child: PillButton(
                    label: ctaLabel,
                    icon: ctaIcon,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onCta?.call();
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
