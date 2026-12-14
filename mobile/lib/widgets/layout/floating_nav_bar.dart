import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../motion.dart';

class NavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const NavItem(this.label, this.icon, this.activeIcon);
}

/// Floating pill-shaped bottom navigation on frosted glass. The active item
/// is an elevated filled circle in the primary color that slides between
/// items on a spring, with the label kept under every icon.
///
/// Hidden while the keyboard is open, so it never sits on top of an input.
class FloatingNavBar extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onSelect;

  const FloatingNavBar({
    super.key,
    required this.items,
    required this.index,
    required this.onSelect,
  });

  static const double barHeight = 66;
  static const double _circle = 50;

  /// How far the active circle rises above the bar.
  static const double _lift = 14;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, _lift, 16, bottomInset + 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SizedBox(
            height: barHeight,
            child: LayoutBuilder(
              builder: (context, c) {
                final slot = c.maxWidth / items.length;
                final circleLeft = slot * index + (slot - _circle) / 2;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Glass pill.
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          boxShadow: p.floatingShadow,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.card.withValues(alpha: 0.82),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(color: p.glassBorder),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Sliding active circle.
                    AnimatedPositioned(
                      duration: Motion.of(context, Motion.springDuration),
                      curve: Motion.spring,
                      left: circleLeft,
                      top: -_lift,
                      width: _circle,
                      height: _circle,
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [p.primary, p.brandAction],
                            ),
                            border: Border.all(color: p.card, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: p.primary.withValues(alpha: 0.45),
                                blurRadius: 18,
                                spreadRadius: -4,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: AnimatedSwitcher(
                            duration: Motion.of(context, Motion.fast),
                            transitionBuilder: (child, a) => ScaleTransition(
                              scale: a,
                              child: FadeTransition(opacity: a, child: child),
                            ),
                            child: Icon(
                              items[index].activeIcon,
                              key: ValueKey(index),
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Tap targets, icons and labels.
                    Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(
                            child: _NavSlot(
                              item: items[i],
                              active: i == index,
                              onTap: () => onSelect(i),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  const _NavSlot({
    required this.item,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // The active icon lives in the sliding circle above.
              AnimatedOpacity(
                duration: Motion.of(context, Motion.fast),
                opacity: active ? 0 : 1,
                child: Icon(item.icon, size: 23, color: p.textTertiary),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: Motion.of(context, Motion.fast),
                // Merge so the label keeps the app's font family.
                style: DefaultTextStyle.of(context).style.merge(
                  TextStyle(
                    fontSize: 10.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                    color: active ? p.primaryStrong : p.textTertiary,
                  ),
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
