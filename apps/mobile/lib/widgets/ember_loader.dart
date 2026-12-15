import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';
import 'ember_mark.dart';

/// Shared Ember wait state: soft gold glow + a gently spinning outer ring.
///
/// Motion stays understated — ~360ms ease-out breathe, slow ring spin,
/// warm gold on midnight.
class EmberLoader extends StatefulWidget {
  const EmberLoader({
    super.key,
    this.size = 56,
    this.label,
    this.showWordmark = false,
  });

  /// Edge length of the Ember mark.
  final double size;

  /// Optional quiet caption under the mark.
  final String? label;

  /// When true, shows the Ember wordmark under the mark (splash use).
  final bool showWordmark;

  @override
  State<EmberLoader> createState() => _EmberLoaderState();
}

class _EmberLoaderState extends State<EmberLoader>
    with TickerProviderStateMixin {
  late final AnimationController _breatheController;
  late final AnimationController _spinController;
  late final Animation<double> _breathe;

  @override
  void initState() {
    super.initState();
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )..repeat(reverse: true);
    _breathe = CurvedAnimation(
      parent: _breatheController,
      curve: Curves.easeOut,
    );

    // Full revolution is deliberately slow so the ring feels premium, not busy.
    // Local ease still follows the 250–400ms motion language via the breathe.
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _breatheController.dispose();
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    final size = widget.size;
    final glowPad = size * 0.38;
    final ringSize = size + glowPad;

    return Semantics(
      label: widget.label ?? 'Loading',
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_breathe, _spinController]),
            builder: (context, child) {
              final t = _breathe.value;
              final glowOpacity = 0.16 + (0.28 * t);
              final scale = 0.985 + (0.03 * t);
              final blur = size * (0.10 + 0.08 * t);
              final ringOpacity = 0.42 + (0.28 * t);
              final ringStroke = math.max(1.5, size * 0.028);

              return Transform.scale(
                scale: scale,
                child: SizedBox(
                  width: size + glowPad * 2,
                  height: size + glowPad * 2,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: ringSize,
                        height: ringSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: glowOpacity),
                              blurRadius: blur,
                              spreadRadius: size * 0.04 * t,
                            ),
                          ],
                        ),
                      ),
                      Transform.rotate(
                        angle: _spinController.value * 2 * math.pi,
                        child: CustomPaint(
                          size: Size(ringSize, ringSize),
                          painter: _EmberOrbitRingPainter(
                            color: accent.withValues(alpha: ringOpacity),
                            strokeWidth: ringStroke,
                            softColor: accent.withValues(
                              alpha: ringOpacity * 0.35,
                            ),
                          ),
                        ),
                      ),
                      child!,
                    ],
                  ),
                ),
              );
            },
            child: EmberMark(size: size),
          ),
          if (widget.showWordmark) ...[
            const SizedBox(height: 4),
            Text(
              'Ember',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: dark
                        ? EmberColors.textPrimaryDark
                        : EmberColors.textPrimaryLight,
                    letterSpacing: 0.4,
                  ),
            ),
          ],
          if (widget.label != null) ...[
            SizedBox(height: widget.showWordmark ? 10 : 16),
            Text(
              widget.label!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: secondary,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Soft gold orbit arc around the Ember mark — incomplete ring so spin reads.
class _EmberOrbitRingPainter extends CustomPainter {
  _EmberOrbitRingPainter({
    required this.color,
    required this.strokeWidth,
    required this.softColor,
  });

  final Color color;
  final double strokeWidth;
  final Color softColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    // Faint full guide so the orbit feels anchored, not sparse.
    final guide = Paint()
      ..color = softColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.55
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, guide);

    // Primary glowing arc — the piece that spins.
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    const sweep = math.pi * 1.15;
    const start = -math.pi / 2;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      sweep,
      false,
      arc,
    );

    // Short brighter head for a quiet sense of direction.
    final head = Paint()
      ..color = color.withValues(alpha: math.min(1.0, color.a + 0.25))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 1.15
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start + sweep - 0.35,
      0.35,
      false,
      head,
    );
  }

  @override
  bool shouldRepaint(covariant _EmberOrbitRingPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.softColor != softColor;
  }
}

/// Full-screen cold-start / bootstrap splash. Dark by default.
class EmberSplashScreen extends StatelessWidget {
  const EmberSplashScreen({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EmberColors.midnight,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF22274A),
              EmberColors.midnight,
              Color(0xFF16192E),
            ],
            stops: [0, 0.45, 1],
          ),
        ),
        child: Center(
          child: EmberLoader(
            size: 88,
            showWordmark: true,
            label: label,
          ),
        ),
      ),
    );
  }
}
