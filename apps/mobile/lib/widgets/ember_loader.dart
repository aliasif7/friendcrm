import 'package:flutter/material.dart';

import '../theme/ember_theme.dart';
import 'ember_mark.dart';

/// Shared Ember wait state: soft gold glow around the spinning Ember mark.
///
/// The orbit ring lives on [EmberMark] (same spin as splash). This loader adds
/// the quiet breathe / glow used while waiting.
class EmberLoader extends StatefulWidget {
  const EmberLoader({
    super.key,
    this.size = 56,
    this.label,
  });

  /// Edge length of the Ember mark.
  final double size;

  /// Optional quiet caption under the mark (never the Ember wordmark).
  final String? label;

  @override
  State<EmberLoader> createState() => _EmberLoaderState();
}

class _EmberLoaderState extends State<EmberLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breatheController;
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
  }

  @override
  void dispose() {
    _breatheController.dispose();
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
                      child!,
                    ],
                  ),
                ),
              );
            },
            child: EmberMark(size: size),
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 16),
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
            label: label,
          ),
        ),
      ),
    );
  }
}
