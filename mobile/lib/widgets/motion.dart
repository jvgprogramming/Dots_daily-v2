import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Shared animation timings, so motion feels the same on every screen.
///
/// Micro feedback 120–200ms · morph/layout 300–450ms · chart draw-ons
/// 600–900ms · springs (stiffness 300, damping 30) for expand and slide.
class Motion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 520);
  static const Duration stagger = Duration(milliseconds: 70);

  /// Shared-element morphs and layout changes.
  static const Duration morph = Duration(milliseconds: 420);

  /// Charts drawing on and numbers counting up.
  static const Duration chart = Duration(milliseconds: 850);

  /// Delay between bars of a bar chart as they grow in.
  static const Duration barStagger = Duration(milliseconds: 40);

  /// Long enough for [spring] to settle.
  static const Duration springDuration = Duration(milliseconds: 560);

  static const Curve emphasized = Curves.easeOutCubic;

  /// A critically-damped-ish spring (stiffness 300, damping 30, mass 1)
  /// expressed as a curve, for the nav indicator and expanding cards.
  static const Curve spring = SpringCurve();

  /// True when the user turned on "Remove animations" in the phone's
  /// accessibility settings. Animations should then jump to their end state.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [d], or zero when the user asked for reduced motion.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

/// Spring physics sampled as a [Curve], so it can drive implicit animations
/// (AnimatedPositioned, AnimatedContainer…) over [Motion.springDuration].
class SpringCurve extends Curve {
  const SpringCurve();

  static final SpringSimulation _sim = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 300, damping: 30),
    0,
    1,
    0,
  );

  @override
  double transformInternal(double t) {
    final seconds = Motion.springDuration.inMicroseconds / 1e6;
    return _sim.x(t * seconds);
  }
}

/// Builds its child with `visible == false` until the widget first scrolls
/// into view, then rebuilds once with `visible == true` — the Flutter take on
/// an IntersectionObserver. Charts use it so they draw on only when seen, and
/// only once per visit.
class RevealOnView extends StatefulWidget {
  final Widget Function(BuildContext context, bool visible) builder;

  /// How far into the viewport (0–1 of its height) the top edge must come.
  final double threshold;

  const RevealOnView({super.key, required this.builder, this.threshold = 0.92});

  @override
  State<RevealOnView> createState() => _RevealOnViewState();
}

class _RevealOnViewState extends State<RevealOnView> {
  bool _visible = false;
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_visible) return;
    if (Motion.reduced(context)) {
      _visible = true;
      return;
    }
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_check);
      _position = position?..addListener(_check);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_visible || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.sizeOf(context).height;
    if (top < screen * widget.threshold && top + box.size.height > 0) {
      _position?.removeListener(_check);
      setState(() => _visible = true);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _visible);
}

/// A number that counts up from 0 once [run] is true, and afterwards animates
/// from its old value to each new one instead of jumping.
class CountUp extends StatelessWidget {
  final num value;
  final bool run;
  final TextStyle? style;
  final String suffix;
  final String prefix;
  final int decimals;
  final Duration duration;
  final TextAlign? textAlign;

  const CountUp({
    super.key,
    required this.value,
    this.run = true,
    this.style,
    this.suffix = '',
    this.prefix = '',
    this.decimals = 0,
    this.duration = Motion.chart,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: run ? value.toDouble() : 0),
      duration: Motion.of(context, duration),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        '$prefix${v.toStringAsFixed(decimals)}$suffix',
        style: style,
        textAlign: textAlign,
      ),
    );
  }
}

/// Scales its child up and back once whenever [trigger] changes — used on
/// status chips and trend arrows so a changed value draws the eye.
class PulseOnChange extends StatefulWidget {
  final Object? trigger;
  final Widget child;

  const PulseOnChange({super.key, required this.trigger, required this.child});

  @override
  State<PulseOnChange> createState() => _PulseOnChangeState();
}

class _PulseOnChangeState extends State<PulseOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(covariant PulseOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && !Motion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: 1 + 0.12 * math.sin(_c.value * math.pi),
        child: child,
      ),
    );
  }
}

/// Fades its child in while sliding it up a few pixels. Give siblings an
/// increasing [index] to make them appear one after another.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final double offset;
  final Duration duration;

  /// Overrides the index-based stagger delay when set.
  final Duration? delay;

  /// Grow from 96% while fading in (for cards floating onto a hero).
  final bool scale;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = 18,
    this.duration = Motion.slow,
    this.delay,
    this.scale = false,
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Motion.emphasized,
  );
  Timer? _delay;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    // A Timer (not Future.delayed) so it can be cancelled if the widget is
    // removed before the delay ends.
    _delay = Timer(widget.delay ?? Motion.stagger * widget.index, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(0, widget.offset * (1 - _curve.value)),
          child: widget.scale
              ? Transform.scale(scale: 0.96 + 0.04 * _curve.value, child: child)
              : child,
        ),
      ),
    );
  }
}

/// Shrinks its child slightly while a finger is down, for tactile cards.
///
/// Uses a raw [Listener] rather than a gesture detector, so taps still reach
/// any buttons or InkWells inside the child.
class PressableScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final bool enabled;

  const PressableScale({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
    this.enabled = true,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  void _set(bool value) {
    if (!widget.enabled || _down == value) return;
    setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: Motion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Counts up to [value] on first build, and animates between values after.
class AnimatedCount extends StatelessWidget {
  final num value;
  final TextStyle? style;
  final String suffix;
  final Duration duration;

  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.suffix = '',
    this.duration = const Duration(milliseconds: 900),
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: Motion.reduced(context) ? Duration.zero : duration,
      curve: Motion.emphasized,
      builder: (context, v, _) => Text('${v.round()}$suffix', style: style),
    );
  }
}

/// Shakes its child sideways each time [trigger] changes, e.g. to flag a
/// failed sign-in.
class ShakeOnChange extends StatefulWidget {
  final Object? trigger;
  final Widget child;

  const ShakeOnChange({super.key, required this.trigger, required this.child});

  @override
  State<ShakeOnChange> createState() => _ShakeOnChangeState();
}

class _ShakeOnChangeState extends State<ShakeOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(covariant ShakeOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && !Motion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        // Three swings that die out: sin gives the back-and-forth,
        // (1 - t) shrinks each swing.
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 6) * 10 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}
