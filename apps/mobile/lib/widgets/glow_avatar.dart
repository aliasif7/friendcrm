import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';
import '../theme/warmth.dart';

/// Initials avatar with a warmth ring. Contacts do not store photos yet,
/// so the mark itself carries full color, dimming, or grayscale.
class GlowAvatar extends StatefulWidget {
  const GlowAvatar({
    super.key,
    required this.name,
    required this.warmth,
    this.size = 48,
    this.pulse = false,
  });

  final String name;
  final GlowWarmth warmth;
  final double size;
  final bool pulse;

  @override
  State<GlowAvatar> createState() => _GlowAvatarState();
}

class _GlowAvatarState extends State<GlowAvatar> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    if (widget.pulse) _pulse.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant GlowAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !oldWidget.pulse) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String get _initials {
    final parts = widget.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '·';
    if (parts.length == 1) {
      final s = parts.first;
      return s.substring(0, s.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final warm = widget.warmth == GlowWarmth.warm;
    final cooling = widget.warmth == GlowWarmth.cooling;
    final cold = widget.warmth == GlowWarmth.cold;

    final ringWidth = warm ? 2.4 : (cooling ? 1.4 : 0.0);
    final glowOpacity = warm ? 0.45 : (cooling ? 0.18 : 0.0);
    final avatarOpacity = cold ? 0.78 : 1.0;

    Widget face = Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark ? EmberColors.surfaceRaised : const Color(0xFFF3EDE0),
      ),
      child: Text(
        _initials,
        style: TextStyle(
          fontFamily: EmberTheme.headingFamily,
          fontWeight: FontWeight.w600,
          fontSize: widget.size * 0.32,
          color: cold
              ? (dark ? EmberColors.textSecondaryDark : EmberColors.textSecondaryLight)
              : (dark ? EmberColors.textPrimaryDark : EmberColors.textPrimaryLight),
        ),
      ),
    );

    if (cold) {
      face = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          // 70% grayscale: retain 30% of the original chroma.
          0.44812, 0.50052, 0.05136, 0, 0,
          0.14812, 0.80052, 0.05136, 0, 0,
          0.14812, 0.50052, 0.35136, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: face,
      );
    }

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_pulse.value);
        final pulseBoost = widget.pulse || _pulse.isAnimating ? (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0) : 0.0;
        final scale = 1 + (pulseBoost * 0.06);
        return Transform.scale(
          scale: scale,
          child: AnimatedOpacity(
            duration: EmberTheme.motion,
            curve: EmberTheme.motionCurve,
            opacity: avatarOpacity,
            child: AnimatedContainer(
              duration: EmberTheme.motion,
              curve: EmberTheme.motionCurve,
              width: widget.size + 10,
              height: widget.size + 10,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: ringWidth == 0
                    ? null
                    : Border.all(
                        color: accent.withValues(alpha: warm ? 0.95 : 0.55),
                        width: ringWidth,
                      ),
                boxShadow: glowOpacity == 0 && pulseBoost == 0
                    ? const []
                    : [
                        BoxShadow(
                          color: accent.withValues(
                            alpha: (glowOpacity + pulseBoost * 0.35).clamp(0.0, 0.8),
                          ),
                          blurRadius: 16,
                          spreadRadius: warm ? 1 : 0,
                        ),
                      ],
              ),
              child: child,
            ),
          ),
        );
      },
      child: face,
    );
  }
}
