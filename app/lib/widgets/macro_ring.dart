import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A progress ring for one macro against its target.
///
/// Overshoot is drawn as a second, darker arc rather than by letting the ring wrap
/// around: going 300 kcal over should look different from being 300 kcal in, and a
/// wrapped ring makes those two states identical.
class MacroRing extends StatelessWidget {
  final String label;
  final double value;
  final double target;
  final String unit;
  final Color color;
  final double size;

  const MacroRing({
    super.key,
    required this.label,
    required this.value,
    required this.target,
    required this.color,
    this.unit = 'g',
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) {
    final hasTarget = target > 0;
    final fraction = hasTarget ? (value / target).clamp(0.0, 1.0) : 0.0;
    final over = hasTarget && value > target ? ((value - target) / target).clamp(0.0, 1.0) : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(
              fraction: fraction,
              over: over,
              color: color,
              hasTarget: hasTarget,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value < 10 && unit == 'g'
                        ? value.toStringAsFixed(1)
                        : value.round().toString(),
                    style: TextStyle(
                      fontSize: size * 0.24,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.text,
                      height: 1.1,
                    ),
                  ),
                  if (hasTarget)
                    Text(
                      '/${target.round()}',
                      style: TextStyle(fontSize: size * 0.15, color: AppTheme.textDim),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textDim),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final double over;
  final Color color;
  final bool hasTarget;

  _RingPainter({
    required this.fraction,
    required this.over,
    required this.color,
    required this.hasTarget,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.10;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    const start = -math.pi / 2;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = AppTheme.border;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);

    if (!hasTarget) return;

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, start, math.pi * 2 * fraction, false, arc);

    if (over > 0) {
      final overPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.55
        ..strokeCap = StrokeCap.round
        ..color = AppTheme.bad;
      final inset = stroke * 0.9;
      final innerRect = rect.deflate(inset);
      canvas.drawArc(innerRect, start, math.pi * 2 * over, false, overPaint);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.over != over || old.color != color;
}
