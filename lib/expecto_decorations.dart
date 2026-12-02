import 'package:flutter/material.dart';

class ExpectoBackgroundPainter extends CustomPainter {
  const ExpectoBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final goldStroke = Paint()
      ..color = const Color(0xFFD4A855).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final goldFill = Paint()
      ..color = const Color(0xFFD4A855).withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;

    final faintRing = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // 1. Faint concentric rings bottom-left
    canvas.drawCircle(Offset(size.width * 0.05, size.height * 0.85), size.width * 0.35, faintRing);
    canvas.drawCircle(Offset(size.width * 0.05, size.height * 0.85), size.width * 0.55, faintRing);

    // 2. Faint concentric rings top-right
    canvas.drawCircle(Offset(size.width * 0.95, size.height * 0.15), size.width * 0.30, faintRing);
    canvas.drawCircle(Offset(size.width * 0.95, size.height * 0.15), size.width * 0.48, faintRing);

    // 3. Curved arc with node dots (kiri atas)
    final arcPath = Path();
    arcPath.moveTo(0, size.height * 0.18);
    arcPath.quadraticBezierTo(
      size.width * 0.25,
      size.height * 0.14,
      size.width * 0.38,
      size.height * 0.22,
    );
    canvas.drawPath(arcPath, goldStroke);
    canvas.drawCircle(Offset(size.width * 0.38, size.height * 0.22), 3.0, goldFill);
    canvas.drawCircle(Offset(size.width * 0.18, size.height * 0.15), 2.0, goldFill);

    // 4. Tech line segment with dots (kanan bawah)
    canvas.drawLine(
      Offset(size.width * 0.65, size.height * 0.88),
      Offset(size.width * 0.90, size.height * 0.84),
      goldStroke,
    );
    canvas.drawCircle(Offset(size.width * 0.65, size.height * 0.88), 2.5, goldFill);
    canvas.drawCircle(Offset(size.width * 0.90, size.height * 0.84), 3.0, goldFill);

    // 5. Scattered micro dots
    canvas.drawCircle(Offset(size.width * 0.82, size.height * 0.28), 2.2, goldFill);
    canvas.drawCircle(Offset(size.width * 0.88, size.height * 0.33), 1.8, goldFill);
    canvas.drawCircle(Offset(size.width * 0.15, size.height * 0.65), 2.0, goldFill);

    // 6. Geometric diamond accent
    _drawDiamond(canvas, Offset(size.width * 0.85, size.height * 0.60), 6.0, goldStroke);
  }

  void _drawDiamond(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius, center.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
