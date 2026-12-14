import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

enum PillVariant {
  /// Solid brand green — the one primary action on a screen.
  primary,

  /// Soft green tint with green text.
  secondary,

  /// Outline only.
  ghost,

  /// White pill on a primary-colored panel.
  onPrimary,

  /// Destructive outline (log out).
  danger,
}

/// Full-width pill button that morphs: pill → spinner circle while [busy] →
/// checkmark circle when [successTick] changes → back to the pill.
class PillButton extends StatefulWidget {
  final String label;
  final IconData? icon;

  /// Draws [icon] before the label instead of after it.
  final bool leadingIcon;
  final VoidCallback? onPressed;
  final bool busy;

  /// Bump this after an async action succeeds to flash the checkmark.
  final int successTick;
  final PillVariant variant;
  final double height;

  /// Fill the available width (the default for bottom-of-screen CTAs).
  final bool expand;

  const PillButton({
    super.key,
    required this.label,
    this.icon,
    this.leadingIcon = false,
    this.onPressed,
    this.busy = false,
    this.successTick = 0,
    this.variant = PillVariant.primary,
    this.height = 54,
    this.expand = true,
  });

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _success = false;
  Timer? _successTimer;

  @override
  void didUpdateWidget(covariant PillButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.successTick != oldWidget.successTick) {
      _successTimer?.cancel();
      setState(() => _success = true);
      _successTimer = Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _success = false);
      });
    }
  }

  @override
  void dispose() {
    _successTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onPressed != null && !widget.busy && !_success;
    final collapsed = widget.busy || _success;

    final (Color bg, Color fg, Color? border) = switch (widget.variant) {
      PillVariant.primary => (p.brandAction, Colors.white, null),
      PillVariant.secondary => (p.primarySoft, p.primaryStrong, null),
      PillVariant.ghost => (Colors.transparent, p.textPrimary, p.border),
      PillVariant.onPrimary => (Colors.white, p.primaryStrong, null),
      PillVariant.danger => (
          Colors.transparent,
          p.danger,
          p.danger.withValues(alpha: 0.45),
        ),
    };
    final idleDisabled = widget.onPressed == null && !collapsed;

    Widget content(bool bounded) => AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: a, child: child),
      ),
      child: widget.busy
          ? SizedBox(
              key: const ValueKey('busy'),
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
            )
          : _success
              ? Icon(
                  Icons.check_rounded,
                  key: const ValueKey('ok'),
                  color: fg,
                  size: 26,
                )
              : _label(fg, bounded: bounded),
    );

    final shadow = widget.variant == PillVariant.primary && !idleDisabled
        ? [
            BoxShadow(
              color: p.primary.withValues(alpha: 0.35),
              blurRadius: 22,
              spreadRadius: -8,
              offset: const Offset(0, 10),
            ),
          ]
        : null;

    // [labelWidth] is the full pill width: while the pill shrinks to a circle
    // the fading label keeps that width (clipped) instead of overflowing.
    Widget button({double? width, double? labelWidth}) => AnimatedContainer(
          duration: Motion.of(context, Motion.morph),
          curve: Motion.spring,
          width: width,
          height: widget.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: idleDisabled ? bg.withValues(alpha: bg.a * 0.5) : bg,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: border != null ? Border.all(color: border, width: 1.4) : null,
            boxShadow: shadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: enabled ? widget.onPressed : null,
              child: Opacity(
                opacity: idleDisabled ? 0.6 : 1,
                child: labelWidth == null
                    ? Center(widthFactor: 1, child: content(false))
                    : OverflowBox(
                        minWidth: 0,
                        maxWidth: labelWidth,
                        child: Center(child: content(true)),
                      ),
              ),
            ),
          ),
        );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.busy ? '${widget.label}, in progress' : null,
      child: PressableScale(
        enabled: enabled,
        child: LayoutBuilder(
          builder: (context, c) {
            if (widget.expand && c.hasBoundedWidth) {
              final full = c.maxWidth;
              return Center(
                child: button(
                  width: collapsed ? widget.height : full,
                  labelWidth: full,
                ),
              );
            }
            // Hugging its content: no width morph, the content just swaps.
            return AnimatedSize(
              duration: Motion.of(context, Motion.morph),
              curve: Motion.spring,
              child: button(),
            );
          },
        ),
      ),
    );
  }

  Widget _label(Color fg, {required bool bounded}) {
    final style = TextStyle(
      fontSize: 15.5,
      fontWeight: FontWeight.w700,
      color: fg,
      letterSpacing: -0.1,
    );
    // Flexible (ellipsis) only when the width is bounded by the pill.
    final Widget text = bounded
        ? Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          )
        : Text(widget.label, maxLines: 1, style: style);
    final icon = widget.icon == null
        ? null
        : Icon(widget.icon, size: 20, color: fg);

    return Padding(
      key: ValueKey('label-${widget.label}'),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null && widget.leadingIcon) ...[
            icon,
            const SizedBox(width: 10),
          ],
          text,
          if (icon != null && !widget.leadingIcon) ...[
            const SizedBox(width: 10),
            icon,
          ],
        ],
      ),
    );
  }
}

/// surface: frosted, on the backdrop · soft: brand tint, on white cards ·
/// onPrimary: white glass on a green panel · primary: solid brand green.
enum CircleTone { surface, soft, onPrimary, primary }

/// Round icon button (search, notifications, back…) on a soft surface.
/// 44px minimum so it is an easy touch target.
class CircleIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final CircleTone tone;
  final double size;

  /// Shows a small dot (true) or nothing (false/null).
  final bool badge;

  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.tone = CircleTone.surface,
    this.size = 44,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color bg, Color fg, Color? border) = switch (tone) {
      CircleTone.surface => (p.glassFill, p.textPrimary, p.glassBorder),
      CircleTone.soft => (p.primarySoft, p.primaryStrong, null),
      CircleTone.onPrimary => (
          Colors.white.withValues(alpha: 0.18),
          Colors.white,
          Colors.white.withValues(alpha: 0.26),
        ),
      CircleTone.primary => (p.brandAction, Colors.white, null),
    };
    final enabled = onPressed != null;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: PressableScale(
          pressedScale: 0.9,
          enabled: enabled,
          child: AnimatedOpacity(
            duration: Motion.fast,
            opacity: enabled ? 1 : 0.45,
            child: Material(
              color: bg,
              shape: CircleBorder(
                side: border == null ? BorderSide.none : BorderSide(color: border),
              ),
              elevation: 0,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(icon, color: fg, size: size * 0.45),
                      if (badge)
                        Positioned(
                          top: size * 0.22,
                          right: size * 0.24,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: p.danger,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
