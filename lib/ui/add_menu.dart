import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';
import 'palettes.dart';

class AddMenuItem {
  const AddMenuItem(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// A small menu that grows out of the button with the key [button] and stands
/// right above it. The rest of the screen stays visible; a tap there, or back,
/// closes the menu. Completes when it is closed.
Future<void> showAddMenuAbove(
  BuildContext context, {
  required GlobalKey button,
  required String label,
  required List<AddMenuItem> items,
}) =>
    Navigator.of(context).push(_AddMenuRoute(
      button: button,
      label: label,
      items: items,
      transitionDuration: motion(context, 180),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ));

class _AddMenuRoute extends PopupRoute<void> {
  _AddMenuRoute({
    required this.button,
    required this.label,
    required this.items,
    required this.transitionDuration,
    required this.barrierLabel,
  });

  final GlobalKey button;
  final String label;
  final List<AddMenuItem> items;

  @override
  final Duration transitionDuration;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  static const _gap = 10.0;
  static const _margin = 16.0;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final top = MediaQuery.paddingOf(context).top + _gap;
    final grow = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    // Runs again when the phone is turned, after the button has its new place.
    return LayoutBuilder(builder: (context, screen) {
      final box = button.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return const SizedBox.shrink();
      final at = box.localToGlobal(Offset.zero) & box.size;
      return Stack(
        children: [
          Positioned(
            right: screen.maxWidth - at.right,
            bottom: screen.maxHeight - at.top + _gap,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(0, at.right - _margin),
                maxHeight: math.max(0, at.top - _gap - top),
              ),
              child: FadeTransition(
                opacity: grow,
                child: ScaleTransition(
                  scale: Tween(begin: 0.8, end: 1.0).animate(grow),
                  alignment: Alignment.bottomRight,
                  child: _Menu(label: label, items: items),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.label, required this.items});

  final String label;
  final List<AddMenuItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = BorderRadius.circular(22);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 6)),
            BoxShadow(color: AppColors.of(context).glow, blurRadius: 20, spreadRadius: -4),
          ],
        ),
        child: Material(
          color: scheme.surfaceContainerHigh,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: shape,
            side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(6),
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final item in items) _Row(item)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.item);

  final AddMenuItem item;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.pop(context);
            item.onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 18, 6),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(item.icon, size: 22, color: scheme.onSecondaryContainer),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      item.label,
                      style: t.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
