import 'package:flutter/material.dart';

/// In-app Ember mark, clipped to the same rounded glow used on the launcher icon.
class EmberMark extends StatelessWidget {
  const EmberMark({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Ember',
      ),
    );
  }
}
