import 'package:flutter/material.dart';

/// A CustomPainter that renders framing grid overlays and/or a top/bottom
/// shaded overlay ("blind spots") over the camera preview for social media recording.
class RuleOfThirdsPainter extends CustomPainter {
  final Color lineColor;
  final double strokeWidth;
  final String mode; // 'off', 'grid', 'safeZone', 'gridAndSafeZone'
  final double safeAreaPercentage; // 10.0 to 40.0, defaults to 20.0

  RuleOfThirdsPainter({
    this.lineColor = const Color(0xB3FFFFFF), // 70% opacity white
    this.strokeWidth = 2.5,
    this.mode = 'grid',
    this.safeAreaPercentage = 20.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == 'off') return;

    final drawGrid = mode == 'grid' || mode == 'gridAndSafeZone';
    final drawSafeZone = mode == 'safeZone' || mode == 'gridAndSafeZone';

    // 1. Draw Top & Bottom Shaded "Blind Spots" Overlay
    if (drawSafeZone) {
      final ratio = (safeAreaPercentage / 100.0).clamp(0.05, 0.45);
      final topShadeHeight = size.height * ratio;
      final bottomShadeStart = size.height * (1.0 - ratio);
      final pctText = '${safeAreaPercentage.round()}%';

      // Dark semi-transparent shade
      final shadePaint = Paint()
        ..color =
            const Color(0x99000000) // 60% black opacity
        ..style = PaintingStyle.fill;

      // Top blind spot rect
      canvas.drawRect(
        Rect.fromLTRB(0, 0, size.width, topShadeHeight),
        shadePaint,
      );

      // Bottom blind spot rect
      canvas.drawRect(
        Rect.fromLTRB(0, bottomShadeStart, size.width, size.height),
        shadePaint,
      );

      // Boundary line paints (bright warning line with shadow)
      final boundaryShadowPaint = Paint()
        ..color = Colors.black87
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke;

      final boundaryPaint = Paint()
        ..color =
            const Color(0xFFFFC107) // Amber accent
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      // Top boundary line
      canvas.drawLine(
        Offset(0, topShadeHeight),
        Offset(size.width, topShadeHeight),
        boundaryShadowPaint,
      );
      canvas.drawLine(
        Offset(0, topShadeHeight),
        Offset(size.width, topShadeHeight),
        boundaryPaint,
      );

      // Bottom boundary line
      canvas.drawLine(
        Offset(0, bottomShadeStart),
        Offset(size.width, bottomShadeStart),
        boundaryShadowPaint,
      );
      canvas.drawLine(
        Offset(0, bottomShadeStart),
        Offset(size.width, bottomShadeStart),
        boundaryPaint,
      );

      // Subtle text labels inside shaded areas
      _drawTextLabel(
        canvas: canvas,
        text: '$pctText TOP BLIND SPOT (FB / SOCIAL)',
        offset: Offset(size.width / 2, topShadeHeight - 22),
        alignment: Alignment.bottomCenter,
      );

      _drawTextLabel(
        canvas: canvas,
        text: '$pctText BOTTOM BLIND SPOT (FB / SOCIAL)',
        offset: Offset(size.width / 2, bottomShadeStart + 8),
        alignment: Alignment.topCenter,
      );
    }

    // 2. Draw Rule-of-Thirds Grid Lines
    if (drawGrid) {
      final shadowPaint = Paint()
        ..color = Colors.black38
        ..strokeWidth = strokeWidth + 1.5
        ..style = PaintingStyle.stroke;

      final paint = Paint()
        ..color = lineColor
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke;

      final eyeShadowPaint = Paint()
        ..color = Colors.black54
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke;

      final eyePaint = Paint()
        ..color =
            const Color(0xFFFFC107) // Bright Amber for eye guide
        ..strokeWidth = 3.0
        ..style = PaintingStyle.stroke;

      // Horizontal Thirds (1/3 and 2/3)
      final h1 = size.height / 3;
      final h2 = (size.height * 2) / 3;

      // Draw dark shadow lines first
      canvas.drawLine(Offset(0, h1), Offset(size.width, h1), shadowPaint);
      canvas.drawLine(Offset(0, h2), Offset(size.width, h2), shadowPaint);

      // Vertical Thirds (1/3 and 2/3)
      final v1 = size.width / 3;
      final v2 = (size.width * 2) / 3;

      canvas.drawLine(Offset(v1, 0), Offset(v1, size.height), shadowPaint);
      canvas.drawLine(Offset(v2, 0), Offset(v2, size.height), shadowPaint);

      // Draw main white grid lines over shadow
      canvas.drawLine(Offset(0, h1), Offset(size.width, h1), paint);
      canvas.drawLine(Offset(0, h2), Offset(size.width, h2), paint);
      canvas.drawLine(Offset(v1, 0), Offset(v1, size.height), paint);
      canvas.drawLine(Offset(v2, 0), Offset(v2, size.height), paint);

      // Eye-line guide highlight (bold ticks on upper third line near center)
      final eyeY = h1;
      final centerX = size.width / 2;
      const tickWidth = 36.0;

      canvas.drawLine(
        Offset(centerX - tickWidth, eyeY),
        Offset(centerX + tickWidth, eyeY),
        eyeShadowPaint,
      );
      canvas.drawLine(
        Offset(centerX - tickWidth, eyeY),
        Offset(centerX + tickWidth, eyeY),
        eyePaint,
      );
    }
  }

  void _drawTextLabel({
    required Canvas canvas,
    required String text,
    required Offset offset,
    required Alignment alignment,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.amberAccent.withOpacity(0.95),
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.0,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();

    final dx = offset.dx - (textPainter.width / 2);
    final dy = alignment == Alignment.bottomCenter
        ? offset.dy - textPainter.height
        : offset.dy;

    textPainter.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(covariant RuleOfThirdsPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.mode != mode ||
        oldDelegate.safeAreaPercentage != safeAreaPercentage;
  }
}
