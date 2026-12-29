import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'palettes.dart';

class PillTab {
  const PillTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Floating tab bar with the add button next to it. Lists scroll behind it
/// and fade out, so give them [barPadding] at the bottom.
class PillNavBar extends StatelessWidget {
  const PillNavBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
    this.addKey,
    required this.addIcon,
    required this.addLabel,
    required this.onAdd,
  });

  final List<PillTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  /// Finds the add button, to open something next to it.
  final Key? addKey;
  final IconData addIcon;
  final String addLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    // Same limit as Flutter's own navigation bar: the labels must fit.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [page.withValues(alpha: 0), page.withValues(alpha: 0.92)],
                    stops: const [0, 0.55],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(child: _Pill(tabs: tabs, index: index, onSelect: onSelect)),
                  const SizedBox(width: 12),
                  _AddButton(key: addKey, icon: addIcon, label: addLabel, onTap: onAdd),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom space for a list on a tab: clears the floating bar.
EdgeInsets barPadding(BuildContext context, {double left = 0, double top = 0, double right = 0}) =>
    EdgeInsets.fromLTRB(left, top, right, MediaQuery.paddingOf(context).bottom + 16);

const _height = 60.0;
const _inset = 6.0;

class _Pill extends StatelessWidget {
  const _Pill({required this.tabs, required this.index, required this.onSelect});

  final List<PillTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 280);
    const curve = Curves.easeOutCubic;
    return LayoutBuilder(builder: (context, c) {
      // Every tab but the open one is icon-only, so their widths are known
      // and the highlight can slide between them.
      final room = c.maxWidth - 2 * _inset;
      final idle = ((room - 112) / (tabs.length - 1)).clamp(48.0, 64.0);
      final open = math.min(room - idle * (tabs.length - 1), 132.0);
      return Container(
        height: _height,
        width: 2 * _inset + idle * (tabs.length - 1) + open,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(_height / 2),
          border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
          boxShadow: [BoxShadow(color: AppColors.of(context).glow, blurRadius: 20, spreadRadius: -4)],
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: time,
              curve: curve,
              left: _inset + idle * index - 1,
              top: _inset - 1,
              bottom: _inset - 1,
              width: open,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(_height / 2),
                ),
              ),
            ),
            Positioned.fill(
              left: _inset - 1,
              right: _inset - 1,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    AnimatedContainer(
                      duration: time,
                      curve: curve,
                      width: i == index ? open : idle,
                      child: _TabButton(
                        tab: tabs[i],
                        open: i == index,
                        position: 'Tab ${i + 1} of ${tabs.length}',
                        time: time,
                        onTap: () => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.open,
    required this.position,
    required this.time,
    required this.onTap,
  });

  final PillTab tab;
  final bool open;
  final String position;
  final Duration time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = open ? scheme.onPrimary : scheme.onSurfaceVariant;
    final label = open
        ? Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              tab.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700),
            ),
          )
        : const SizedBox(height: 20);
    return Semantics(
      container: true,
      button: true,
      selected: open,
      label: '${tab.label}\n$position',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(open ? tab.selectedIcon : tab.icon, size: 23, color: color),
            Flexible(
              // AnimatedSize fails on a zero duration, so skip it then.
              child: time == Duration.zero
                  ? label
                  : AnimatedSize(
                      duration: time,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      child: label,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded square in the accent colour. Its icon follows the open tab.
class _AddButton extends StatelessWidget {
  const _AddButton({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final shape = BorderRadius.circular(18);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: shape,
            boxShadow: [BoxShadow(color: AppColors.of(context).glow, blurRadius: 18, spreadRadius: -2)],
          ),
          child: Material(
            color: scheme.primary,
            borderRadius: shape,
            child: InkWell(
              borderRadius: shape,
              onTap: onTap,
              child: SizedBox.square(
                dimension: 56,
                child: AnimatedSwitcher(
                  duration: still ? Duration.zero : const Duration(milliseconds: 200),
                  transitionBuilder: (child, a) =>
                      FadeTransition(opacity: a, child: ScaleTransition(scale: a, child: child)),
                  child: Icon(icon, key: ValueKey(icon), size: 28, color: scheme.onPrimary),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps every tab alive and fades the newly opened one in.
class FadingTabs extends StatefulWidget {
  const FadingTabs({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<FadingTabs> createState() => _FadingTabsState();
}

class _FadingTabsState extends State<FadingTabs> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<Offset> _rise =
      Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(_fade);

  @override
  void didUpdateWidget(FadingTabs old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _rise,
          child: IndexedStack(index: widget.index, children: widget.children),
        ),
      );
}
