import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';
import 'ember_mark.dart';

/// Shared Ember wait state: a soft gold glow pulse around the mark.
///
/// Motion stays understated — ~360ms ease-out breathe, warm gold on midnight.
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _breathe;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )..repeat(reverse: true);
    _breathe = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    final size = widget.size;
    final glowPad = size * 0.38;

    return Semantics(
      label: widget.label ?? 'Loading',
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _breathe,
            builder: (context, child) {
              final t = _breathe.value;
              final glowOpacity = 0.16 + (0.28 * t);
              final scale = 0.985 + (0.03 * t);
              final blur = size * (0.10 + 0.08 * t);

              return Transform.scale(
                scale: scale,
                child: SizedBox(
                  width: size + glowPad * 2,
                  height: size + glowPad * 2,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: size + glowPad,
                        height: size + glowPad,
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
