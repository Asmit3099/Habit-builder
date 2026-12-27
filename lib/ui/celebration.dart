import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The optional sound, played by Android. Off until chosen in Settings.
class Sounds {
  Sounds._();

  static bool enabled = false;

  /// Set by `NativeBridge.attach`; stays null in tests.
  static void Function(String name)? player;

  static void tick() => _play('tick');
  static void success() => _play('success');
  static void _play(String name) {
    if (enabled) player?.call(name);
  }
}

/// Short haptic for everyday ticks, stronger one for completions.
/// Respects the "Haptic feedback" setting via [enabled].
class Haptics {
  Haptics._();

  static bool enabled = true;

  /// With the sound, when that is on.
  static void tick(bool nowDone) {
    if (nowDone) Sounds.tick();
    if (!enabled) return;
    if (nowDone) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void success() {
    Sounds.success();
    if (!enabled) return;
    HapticFeedback.heavyImpact();
    Future.delayed(const Duration(milliseconds: 120), HapticFeedback.mediumImpact);
  }
}

/// Full-screen confetti burst with a message card. Celebrations are kept for
/// big moments (all done today, streak milestones) so they stay special.
void showCelebration(
  BuildContext context, {
  required String title,
  required String message,
  IconData icon = Icons.celebration,
  bool confetti = true,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  Haptics.success();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CelebrationOverlay(
      title: title,
      message: message,
      icon: icon,
      confetti: confetti,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _CelebrationOverlay extends StatefulWidget {
  const _CelebrationOverlay({
    required this.title,
    required this.message,
    required this.icon,
    required this.confetti,
    required this.onDone,
  });

  final String title;
  final String message;
  final IconData icon;
  final bool confetti;
  final VoidCallback onDone;

  @override
  State<_CelebrationOverlay> createState() => _CelebrationOverlayState();
}

class _Particle {
  _Particle(math.Random r, this.color)
      : angle = -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.3,
        speed = 0.55 + r.nextDouble() * 0.75,
        spin = (r.nextDouble() - 0.5) * 12,
        size = 5 + r.nextDouble() * 6,
        isCircle = r.nextBool();

  final double angle;
  final double speed;
  final double spin;
  final double size;
  final bool isCircle;
  final Color color;
}

class _CelebrationOverlayState extends State<_CelebrationOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
        ..forward().whenComplete(widget.onDone);
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    final r = math.Random();
    const colors = [
      Color(0xFF00897B),
      Color(0xFF43A047),
      Color(0xFFFDD835),
      Color(0xFFF4511E),
      Color(0xFF1E88E5),
      Color(0xFFD81B60),
      Color(0xFF8E24AA),
    ];
    _particles = List.generate(90, (i) => _Particle(r, colors[i % colors.length]));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final t = Theme.of(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final v = _c.value;
          // Card pops in, holds, then fades.
          final cardIn = Curves.elasticOut.transform((v / 0.3).clamp(0.0, 1.0));
          final fade = v < 0.8 ? 1.0 : (1 - (v - 0.8) / 0.2).clamp(0.0, 1.0);
          return Stack(
            children: [
              if (widget.confetti && !reduceMotion)
                Positioned.fill(
                  child: CustomPaint(painter: _ConfettiPainter(_particles, v)),
                ),
              Center(
                child: Opacity(
                  opacity: fade,
                  child: Transform.scale(
                    scale: 0.6 + 0.4 * cardIn,
                    child: Semantics(
                      liveRegion: true,
                      label: '${widget.title}. ${widget.message}',
                      child: Material(
                        elevation: 12,
                        borderRadius: BorderRadius.circular(28),
                        color: t.colorScheme.surfaceContainerHigh,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                                maxWidth: math.min(280, MediaQuery.sizeOf(context).width - 104)),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 30,
                                  backgroundColor: t.colorScheme.primaryContainer,
                                  child: Icon(widget.icon, size: 32, color: t.colorScheme.onPrimaryContainer),
                                ),
                                const SizedBox(height: 14),
                                Text(widget.title,
                                    textAlign: TextAlign.center,
                                    style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                Text(widget.message,
                                    textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.particles, this.t);

  final List<_Particle> particles;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.62);
    final gravity = size.height * 1.1;
    final launch = size.height * 1.25;
    final paint = Paint();
    for (final p in particles) {
      final v = launch * p.speed;
      final x = origin.dx + math.cos(p.angle) * v * t;
      final y = origin.dy + math.sin(p.angle) * v * t + 0.5 * gravity * t * t;
      final alpha = t < 0.75 ? 1.0 : (1 - (t - 0.75) / 0.25).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: alpha);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * t);
      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
              const Radius.circular(1.5)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
