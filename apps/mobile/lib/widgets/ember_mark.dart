import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';

/// In-app Ember mark with the same soft orbit ring as the splash loader.
///
/// The ring spins continuously wherever the logo appears (app bar, empty
/// states, settings, welcome, loaders).
class EmberMark extends StatefulWidget {
  const EmberMark({super.key, this.size = 72});

  /// Edge length of the icon itself (ring padding is added outside this).
  final double size;

  @override
  State<EmberMark> createState() => _EmberMarkState();
}

class _EmberMarkState extends State<EmberMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    // Same period as splash / EmberLoader so motion feels continuous.
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final glowPad = size * 0.38;
    final ringSize = size + glowPad;
    final ringStroke = math.max(1.5, size * 0.028);

    return Semantics(
      label: 'Ember',
      image: true,
      child: SizedBox(
        width: size + glowPad * 2,
        height: size + glowPad * 2,
        child: AnimatedBuilder(
          animation: _spinController,
          builder: (context, child) {
            return Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: _spinController.value * 2 * math.pi,
                  child: CustomPaint(
                    size: Size(ringSize, ringSize),
                    painter: EmberOrbitRingPainter(
                      color: accent.withValues(alpha: 0.55),
                      strokeWidth: ringStroke,
                      softColor: accent.withValues(alpha: 0.2),
                    ),
                  ),
                ),
                child!,
              ],
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(size * 0.22),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: size,
              height: size,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft gold orbit arc around the Ember mark. Incomplete so spin reads.
class EmberOrbitRingPainter extends CustomPainter {
  EmberOrbitRingPainter({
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

    final guide = Paint()
      ..color = softColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.55
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, guide);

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
  bool shouldRepaint(covariant EmberOrbitRingPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.softColor != softColor;
  }
}
