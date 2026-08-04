import 'package:flutter/material.dart';

/// A CustomPainter that renders a bold rule-of-thirds grid overlay over the camera preview
/// to assist presenters with optimal face and eye-level framing.
class RuleOfThirdsPainter extends CustomPainter {
  final Color lineColor;
  final double strokeWidth;

  RuleOfThirdsPainter({
    this.lineColor = const Color(0xB3FFFFFF), // 70% opacity white
    this.strokeWidth = 2.5, // Thicker stroke width for visibility
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle dark outline/shadow so grid is visible on light & dark backgrounds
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

  @override
  bool shouldRepaint(covariant RuleOfThirdsPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
