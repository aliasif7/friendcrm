import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../services/contact_photo_picker.dart';
import '../../widgets/ember_loader.dart';

/// Square crop step shown after gallery/camera pick, before the photo is saved.
class ContactPhotoCropScreen extends StatefulWidget {
  const ContactPhotoCropScreen({
    super.key,
    required this.imageBytes,
  });

  final Uint8List imageBytes;

  @override
  State<ContactPhotoCropScreen> createState() => _ContactPhotoCropScreenState();
}

class _ContactPhotoCropScreenState extends State<ContactPhotoCropScreen> {
  img.Image? _decoded;
  String? _loadError;
  bool _saving = false;

  /// 1 = just covers the square; higher zooms in.
  double _scale = 1;
  Offset _offset = Offset.zero;
  Offset? _lastFocal;
  double _baseScale = 1;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final decoded = img.decodeImage(widget.imageBytes);
      if (!mounted) return;
      if (decoded == null) {
        setState(() => _loadError = 'Could not read that photo.');
        return;
      }
      setState(() => _decoded = decoded);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Could not read that photo.');
    }
  }

  double _coverScale(double side, int imageWidth, int imageHeight) {
    return math.max(side / imageWidth, side / imageHeight);
  }

  void _clampOffset(double side, double displayScale, int imageWidth, int imageHeight) {
    final displayW = imageWidth * displayScale;
    final displayH = imageHeight * displayScale;
    final maxDx = math.max(0.0, (displayW - side) / 2);
    final maxDy = math.max(0.0, (displayH - side) / 2);
    _offset = Offset(
      _offset.dx.clamp(-maxDx, maxDx),
      _offset.dy.clamp(-maxDy, maxDy),
    );
  }

  Future<void> _useCrop(double side) async {
    final decoded = _decoded;
    if (decoded == null || _saving) return;

    setState(() => _saving = true);
    try {
      final displayScale =
          _coverScale(side, decoded.width, decoded.height) * _scale;
      final displayW = decoded.width * displayScale;
      final displayH = decoded.height * displayScale;
      final left = (side - displayW) / 2 + _offset.dx;
      final top = (side - displayH) / 2 + _offset.dy;

      var x = ((0 - left) / displayW * decoded.width).round();
      var y = ((0 - top) / displayH * decoded.height).round();
      var cropSide = (side / displayW * decoded.width).round();

      x = x.clamp(0, decoded.width - 1);
      y = y.clamp(0, decoded.height - 1);
      cropSide =
          cropSide.clamp(1, math.min(decoded.width - x, decoded.height - y));

      final cropped = img.copyCrop(
        decoded,
        x: x,
        y: y,
        width: cropSide,
        height: cropSide,
      );
      final resized = img.copyResize(
        cropped,
        width: 384,
        height: 384,
        interpolation: img.Interpolation.average,
      );
      final jpg = img.encodeJpg(resized, quality: 65);
      final encoded = base64Encode(jpg);
      if (encoded.length > ContactPhotoPicker.maxBase64Length) {
        throw StateError(
          'That photo is still a bit large. Try a simpler image.',
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(encoded);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Crop photo'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
      ),
      body: _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
                ),
              ),
            )
          : _decoded == null
              ? const Center(
                  child: EmberLoader(size: 56, label: 'Preparing photo…'),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final side =
                        math.min(constraints.maxWidth, constraints.maxHeight);
                    final decoded = _decoded!;
                    final displayScale =
                        _coverScale(side, decoded.width, decoded.height) *
                            _scale;
                    final displayW = decoded.width * displayScale;
                    final displayH = decoded.height * displayScale;

                    return Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: SizedBox(
                              width: side,
                              height: side,
                              child: ClipRect(
                                child: GestureDetector(
                                  onScaleStart: (details) {
                                    _lastFocal = details.localFocalPoint;
                                    _baseScale = _scale;
                                  },
                                  onScaleUpdate: (details) {
                                    setState(() {
                                      final focal = details.localFocalPoint;
                                      final last = _lastFocal ?? focal;
                                      _offset += focal - last;
                                      _lastFocal = focal;
                                      _scale =
                                          (_baseScale * details.scale).clamp(
                                        1.0,
                                        4.0,
                                      );
                                      _clampOffset(
                                        side,
                                        _coverScale(
                                              side,
                                              decoded.width,
                                              decoded.height,
                                            ) *
                                            _scale,
                                        decoded.width,
                                        decoded.height,
                                      );
                                    });
                                  },
                                  onScaleEnd: (_) => _lastFocal = null,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      const ColoredBox(color: Colors.black),
                                      Positioned(
                                        left: (side - displayW) / 2 + _offset.dx,
                                        top: (side - displayH) / 2 + _offset.dy,
                                        width: displayW,
                                        height: displayH,
                                        child: Image.memory(
                                          widget.imageBytes,
                                          fit: BoxFit.fill,
                                          gaplessPlayback: true,
                                          filterQuality: FilterQuality.medium,
                                        ),
                                      ),
                                      IgnorePointer(
                                        child: CustomPaint(
                                          painter: _CropFramePainter(
                                            color: Colors.white
                                                .withValues(alpha: 0.9),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Pinch and drag to frame the face, then use the photo.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed:
                                      _saving ? null : () => _useCrop(side),
                                  child: Text(
                                    _saving ? 'Saving…' : 'Use photo',
                                  ),
                                ),
                                TextButton(
                                  onPressed: _saving
                                      ? null
                                      : () => Navigator.of(context).pop(),
                                  child: const Text('Cancel'),
                                ),
                              ],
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

class _CropFramePainter extends CustomPainter {
  _CropFramePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    final circle = Path()
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: size.shortestSide / 2 - 2,
        ),
      );
    final overlay = Path()
      ..addRect(rect)
      ..addPath(circle, Offset.zero)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(overlay, paint);

    final border = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2 - 2,
      border,
    );
  }

  @override
  bool shouldRepaint(covariant _CropFramePainter oldDelegate) =>
      oldDelegate.color != color;
}
