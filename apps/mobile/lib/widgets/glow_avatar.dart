import 'dart:convert';

import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';
import '../theme/warmth.dart';

/// Avatar with an optional photo and a gold ring when it is time to reach out.
/// Calm / warm connections stay full color with no glow so they do not look
/// like action items.
class GlowAvatar extends StatefulWidget {
  const GlowAvatar({
    super.key,
    required this.name,
    required this.warmth,
    this.photoData,
    this.size = 48,
    this.pulse = false,
  });

  final String name;
  final GlowWarmth warmth;
  /// Raw base64 JPEG/PNG bytes (no data-URI prefix), or null for initials.
  final String? photoData;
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

  ImageProvider? get _photo {
    final raw = widget.photoData?.trim();
    if (raw == null || raw.isEmpty) return null;
    try {
      final payload = raw.contains(',') ? raw.split(',').last : raw;
      return MemoryImage(base64Decode(payload));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    // Gold glow = reach out. Soft = soon. None = calm/warm connection.
    final reachOut = widget.warmth == GlowWarmth.warm;
    final soon = widget.warmth == GlowWarmth.cooling;

    final ringWidth = reachOut ? 2.4 : (soon ? 1.4 : 0.0);
    final glowOpacity = reachOut ? 0.45 : (soon ? 0.18 : 0.0);
    final photo = _photo;

    Widget face = Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark ? EmberColors.surfaceRaised : const Color(0xFFF3EDE0),
        image: photo == null
            ? null
            : DecorationImage(
                image: photo,
                fit: BoxFit.cover,
              ),
      ),
      child: photo != null
          ? null
          : Text(
              _initials,
              style: TextStyle(
                fontFamily: EmberTheme.headingFamily,
                fontWeight: FontWeight.w600,
                fontSize: widget.size * 0.32,
                color: dark ? EmberColors.textPrimaryDark : EmberColors.textPrimaryLight,
              ),
            ),
    );

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_pulse.value);
        final pulseBoost = widget.pulse || _pulse.isAnimating ? (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0) : 0.0;
        final scale = 1 + (pulseBoost * 0.06);
        return Transform.scale(
          scale: scale,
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
                      color: accent.withValues(alpha: reachOut ? 0.95 : 0.55),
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
                        spreadRadius: reachOut ? 1 : 0,
                      ),
                    ],
            ),
            child: child,
          ),
        );
      },
      child: face,
    );
  }
}
