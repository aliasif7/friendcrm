import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../models/contact.dart';
import '../theme/ember_theme.dart';

class _ChartPoint {
  const _ChartPoint({
    required this.at,
    required this.cumulative,
    required this.event,
  });

  final DateTime at;
  /// Running hello count only — snooze/defer does not increment.
  final int cumulative;
  final ReachOutEvent event;

  bool get isSnooze => event.isSnooze;
}

/// Animated cumulative line chart for reach-out + defer history on contact detail.
///
/// The line height counts hellos only. Snooze/defer marks sit on the line
/// without raising the count.
class ReachOutChart extends StatefulWidget {
  const ReachOutChart({
    super.key,
    required this.events,
  });

  final List<ReachOutEvent> events;

  @override
  State<ReachOutChart> createState() => _ReachOutChartState();
}

class _ReachOutChartState extends State<ReachOutChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _draw;
  late final Animation<double> _progress;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _draw = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _progress = CurvedAnimation(parent: _draw, curve: Curves.easeOutCubic);
    _draw.forward();
  }

  @override
  void didUpdateWidget(covariant ReachOutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.events.length != widget.events.length ||
        !_sameIds(oldWidget.events, widget.events)) {
      _selected = null;
      _draw
        ..reset()
        ..forward();
    }
  }

  bool _sameIds(List<ReachOutEvent> a, List<ReachOutEvent> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  List<_ChartPoint> _buildPoints() {
    // Life updates live in their own list on the contact page; chart is hellos + defers.
    final sorted = widget.events
        .where((e) => e.isReachOut || e.isSnooze)
        .toList()
      ..sort((a, b) => a.contactedAt.compareTo(b.contactedAt));
    final points = <_ChartPoint>[];
    var hellos = 0;
    for (final event in sorted) {
      if (event.isReachOut) hellos += 1;
      points.add(
        _ChartPoint(
          at: event.contactedAt.toLocal(),
          cumulative: hellos,
          event: event,
        ),
      );
    }
    return points;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? EmberColors.accent : EmberColors.accentLight;
    final deferColor = dark ? EmberColors.textSecondaryDark : EmberColors.mutedSlate;
    final points = _buildPoints();

    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Nothing noted yet. When you tap We talked — or defer a nudge — marks will grow here.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final helloCount = points.where((p) => p.event.isReachOut).length;
    final deferCount = points.length - helloCount;
    final selected = _selected == null
        ? null
        : points[_selected!.clamp(0, points.length - 1)];

    String summary;
    if (helloCount == 0 && deferCount > 0) {
      summary = deferCount == 1 ? '1 reminder deferred' : '$deferCount reminders deferred';
    } else if (deferCount == 0) {
      summary = helloCount == 1 ? '1 check-in noted' : '$helloCount check-ins noted';
    } else {
      final helloBit = helloCount == 1 ? '1 check-in' : '$helloCount check-ins';
      final deferBit = deferCount == 1 ? '1 defer' : '$deferCount defers';
      summary = '$helloBit · $deferBit';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          summary,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Gold = reached out · slate = deferred (not a check-in)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  final hit = _hitIndex(
                    details.localPosition,
                    constraints.biggest,
                    points.length,
                  );
                  if (hit == null) return;
                  setState(() => _selected = hit);
                },
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _ReachOutLinePainter(
                        points: points,
                        progress: _progress.value,
                        accent: accent,
                        deferColor: deferColor,
                        gridColor: theme.colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.18),
                        labelColor: theme.colorScheme.onSurfaceVariant,
                        selectedIndex: _selected,
                        textDirection: Directionality.of(context),
                      ),
                      size: constraints.biggest,
                    );
                  },
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: EmberTheme.motion,
          switchInCurve: EmberTheme.motionCurve,
          child: selected == null
              ? Text(
                  key: const ValueKey('hint'),
                  'Tap a point to see that check-in or defer.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  key: ValueKey(selected.event.id),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateFormat.yMMMd().add_jm().format(selected.at),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _detailLabel(selected),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (selected.event.note != null &&
                        selected.event.note!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        selected.event.note!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  String _detailLabel(_ChartPoint selected) {
    if (selected.isSnooze) {
      final days = selected.event.snoozeDays;
      if (days == 1) return 'Deferred — remind tomorrow';
      if (days == 3) return 'Deferred — remind in three days';
      if (days == 7) return 'Deferred — remind next week';
      if (days != null) return 'Deferred — remind in $days days';
      return 'Deferred reminder';
    }
    return 'Check-in #${selected.cumulative}';
  }

  int? _hitIndex(Offset local, Size size, int count) {
    if (count == 0) return null;
    const left = 36.0;
    const right = 12.0;
    const top = 12.0;
    const bottom = 28.0;
    final chartW = size.width - left - right;
    final chartH = size.height - top - bottom;
    if (chartW <= 0 || chartH <= 0) return null;

    final points = _buildPoints();
    final maxY = math.max(1, points.map((p) => p.cumulative).fold(0, math.max)).toDouble();

    var best = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final t = points.length == 1 ? 0.5 : i / (points.length - 1);
      final x = left + chartW * t;
      final norm = points[i].cumulative / maxY;
      final y = top + chartH * (1 - norm.clamp(0.0, 1.0));
      final dist = (local - Offset(x, y)).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = i;
      }
    }
    if (bestDist > 36) return null;
    return best;
  }
}

class _ReachOutLinePainter extends CustomPainter {
  _ReachOutLinePainter({
    required this.points,
    required this.progress,
    required this.accent,
    required this.deferColor,
    required this.gridColor,
    required this.labelColor,
    required this.selectedIndex,
    required this.textDirection,
  });

  final List<_ChartPoint> points;
  final double progress;
  final Color accent;
  final Color deferColor;
  final Color gridColor;
  final Color labelColor;
  final int? selectedIndex;
  final TextDirection textDirection;

  static const _left = 36.0;
  static const _right = 12.0;
  static const _top = 12.0;
  static const _bottom = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final chartW = size.width - _left - _right;
    final chartH = size.height - _top - _bottom;
    if (chartW <= 0 || chartH <= 0) return;

    final maxY = math.max(1, points.map((p) => p.cumulative).fold(0, math.max)).toDouble();
    final minY = 0.0;

    Offset pos(int i) {
      final t = points.length == 1 ? 0.5 : i / (points.length - 1);
      final x = _left + chartW * t;
      final norm = (points[i].cumulative - minY) / (maxY - minY);
      final y = _top + chartH * (1 - norm.clamp(0.0, 1.0));
      return Offset(x, y);
    }

    final guidePaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = _top + chartH * (1 - frac);
      canvas.drawLine(Offset(_left, y), Offset(_left + chartW, y), guidePaint);
    }

    final labelStyle = TextStyle(
      color: labelColor,
      fontSize: 10,
      fontFamily: EmberTheme.bodyFamily,
    );
    _drawLabel(canvas, '${maxY.round()}', Offset(0, _top - 2), labelStyle);
    _drawLabel(
      canvas,
      '0',
      Offset(0, _top + chartH - 10),
      labelStyle,
    );

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final p = pos(i);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        final prev = pos(i - 1);
        final midX = (prev.dx + p.dx) / 2;
        path.cubicTo(midX, prev.dy, midX, p.dy, p.dx, p.dy);
      }
    }

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final totalLen = metrics.fold<double>(0, (s, m) => s + m.length);
    final drawLen = totalLen * progress.clamp(0.0, 1.0);

    final drawn = Path();
    var remaining = drawLen;
    for (final metric in metrics) {
      if (remaining <= 0) break;
      final take = math.min(remaining, metric.length);
      drawn.addPath(metric.extractPath(0, take), Offset.zero);
      remaining -= take;
    }

    if (drawLen > 0) {
      final fillPath = Path.from(drawn);
      final end = _pointAlong(metrics, drawLen) ?? pos(0);
      fillPath.lineTo(end.dx, _top + chartH);
      fillPath.lineTo(pos(0).dx, _top + chartH);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, _top),
          Offset(0, _top + chartH),
          [
            accent.withValues(alpha: 0.28),
            accent.withValues(alpha: 0.02),
          ],
        );
      canvas.drawPath(fillPath, fillPaint);
    }

    final linePaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(drawn, linePaint);

    final glowPaint = Paint()
      ..color = accent.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(drawn, glowPaint);

    final revealed = points.length == 1
        ? (progress > 0.2 ? 1 : 0)
        : (1 + ((points.length - 1) * progress).floor()).clamp(0, points.length);

    for (var i = 0; i < revealed; i++) {
      final p = pos(i);
      final selected = selectedIndex == i;
      final snooze = points[i].isSnooze;
      final color = snooze ? deferColor : accent;
      final r = selected ? 6.0 : (snooze ? 3.5 : 4.0);

      canvas.drawCircle(
        p,
        r + 3,
        Paint()..color = color.withValues(alpha: selected ? 0.35 : 0.18),
      );

      if (snooze) {
        // Hollow slate ring = defer (not a hello).
        canvas.drawCircle(
          p,
          r,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        canvas.drawCircle(
          p,
          r - 1.2,
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
      } else {
        canvas.drawCircle(p, r, Paint()..color = color);
        canvas.drawCircle(
          p,
          r - 1.5,
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
      }
    }

    final idxs = <int>{0, points.length - 1};
    if (points.length > 2) idxs.add(points.length ~/ 2);
    final dateFmt = DateFormat.MMMd();
    for (final i in idxs) {
      final p = pos(i);
      final label = dateFmt.format(points[i].at);
      _drawLabel(
        canvas,
        label,
        Offset(p.dx - 18, _top + chartH + 6),
        labelStyle,
        width: 56,
        align: TextAlign.center,
      );
    }
  }

  Offset? _pointAlong(List<ui.PathMetric> metrics, double distance) {
    var remaining = distance;
    for (final metric in metrics) {
      if (remaining <= metric.length) {
        return metric.getTangentForOffset(remaining)?.position;
      }
      remaining -= metric.length;
    }
    return null;
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset offset,
    TextStyle style, {
    double width = 34,
    TextAlign align = TextAlign.left,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textAlign: align,
      maxLines: 1,
    )..layout(maxWidth: width);
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _ReachOutLinePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accent != accent ||
        oldDelegate.deferColor != deferColor ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.points.length != points.length;
  }
}
