import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

/// Large mixed-weight headline: the [light] words thin, the [bold] key word
/// heavy — "Treatment **Status**" — followed by a small icon chip. Words
/// animate in one after another on first build.
///
/// Screen readers get the whole title as one header.
class EditorialTitle extends StatelessWidget {
  final String light;
  final String bold;
  final IconData? icon;
  final double size;

  /// White text, for titles on a primary-colored surface.
  final bool onPrimary;

  /// Put the bold word first ("**Welcome** back").
  final bool boldFirst;

  const EditorialTitle({
    super.key,
    required this.light,
    required this.bold,
    this.icon,
    this.size = 34,
    this.onPrimary = false,
    this.boldFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = onPrimary ? Colors.white : p.textPrimary;
    final lightStyle = AppType.displayLight(color, size: size);
    final boldStyle = AppType.displayBold(color, size: size);

    final words = <(String, TextStyle)>[
      if (!boldFirst)
        for (final w in light.split(' ').where((w) => w.isNotEmpty))
          (w, lightStyle),
      for (final w in bold.split(' ').where((w) => w.isNotEmpty)) (w, boldStyle),
      if (boldFirst)
        for (final w in light.split(' ').where((w) => w.isNotEmpty))
          (w, lightStyle),
    ];

    final full = boldFirst ? '$bold $light' : '$light $bold';

    return Semantics(
      header: true,
      label: full.trim(),
      excludeSemantics: true,
      child: Wrap(
        spacing: size * 0.24,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < words.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: 60 + 55 * i),
              offset: 12,
              duration: Motion.slow,
              child: Text(words[i].$1, style: words[i].$2),
            ),
          if (icon != null)
            FadeSlideIn(
              delay: Duration(milliseconds: 60 + 55 * words.length),
              scale: true,
              offset: 6,
              child: Padding(
                padding: EdgeInsets.only(top: size * 0.12),
                child: Container(
                  width: size * 0.95,
                  height: size * 0.95,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: onPrimary
                        ? Colors.white.withValues(alpha: 0.18)
                        : p.card,
                    border: Border.all(
                      color: onPrimary
                          ? Colors.white.withValues(alpha: 0.3)
                          : p.borderLight,
                    ),
                    boxShadow: onPrimary ? null : p.cardShadow,
                  ),
                  child: Icon(
                    icon,
                    size: size * 0.48,
                    color: onPrimary ? Colors.white : p.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round avatar with the user's initials on a green gradient and a white
/// ring. Wrap in a [Hero] (see [heroTag]) to morph into the profile avatar.
class AvatarCircle extends StatelessWidget {
  final String initials;
  final double size;
  final Object? heroTag;

  const AvatarCircle({
    super.key,
    required this.initials,
    this.size = 48,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final avatar = Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: p.cardShadow,
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.primary, p.brandAction],
          ),
        ),
        alignment: Alignment.center,
        padding: EdgeInsets.all(size * 0.2),
        // Scales with the circle, so the text stays right mid-morph.
        child: FittedBox(
          child: initials.isEmpty
              ? const Icon(Icons.person_rounded, color: Colors.white)
              : Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    letterSpacing: 0.4,
                  ),
                ),
        ),
      ),
    );
    if (heroTag == null || Motion.reduced(context)) return avatar;
    return Hero(tag: heroTag!, child: avatar);
  }
}

/// White pill holding an avatar and a name — the "user chip" on panels.
class AvatarChip extends StatelessWidget {
  final String initials;
  final String name;
  final VoidCallback? onTap;

  const AvatarChip({
    super.key,
    required this.initials,
    required this.name,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: Colors.white,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvatarCircle(initials: initials, size: 36),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uppercase eyebrow label.
class Eyebrow extends StatelessWidget {
  final String text;
  final Color? color;

  const Eyebrow(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppType.eyebrow(color ?? context.palette.textTertiary),
    );
  }
}
