import 'package:flutter/material.dart';

class OrganicSplashPainter extends CustomPainter {
  const OrganicSplashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    void drawMangaFluidBlob({
      required double scale,
      required List<Color> colors,
      required List<double> stops,
      double strokeAlpha = 0.0,
    }) {
      final w = size.width * 0.46 * scale;
      final h = size.height * 0.44 * scale;

      final rect = Rect.fromCenter(center: Offset(cx, cy), width: w * 2.2, height: h * 2.2);
      final paint = Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.85,
          colors: colors,
          stops: stops,
        ).createShader(rect)
        ..style = PaintingStyle.fill;

      // Siluet organik manga fluid blob persis referensi (melengkung lembut, asimetris, tanpa sudut lancip)
      final path = Path();
      // Start di lengkungan atas tengah
      path.moveTo(cx - w * 0.15, cy - h * 0.90);

      // Lengkungan tonjolan atas kanan
      path.cubicTo(
        cx + w * 0.25, cy - h * 1.05,
        cx + w * 0.65, cy - h * 0.80,
        cx + w * 0.80, cy - h * 0.45,
      );

      // Lengkungan sayap kanan atas
      path.cubicTo(
        cx + w * 0.98, cy - h * 0.20,
        cx + w * 1.05, cy + h * 0.10,
        cx + w * 0.88, cy + h * 0.42,
      );

      // Pinggang kanan bawah meliuk masuk
      path.cubicTo(
        cx + w * 0.75, cy + h * 0.60,
        cx + w * 0.55, cy + h * 0.72,
        cx + w * 0.35, cy + h * 0.88,
      );

      // Tonjolan lobus bawah (bulat melengkung)
      path.cubicTo(
        cx + w * 0.15, cy + h * 1.05,
        cx - w * 0.25, cy + h * 1.05,
        cx - w * 0.48, cy + h * 0.82,
      );

      // Lengkungan sisi kiri bawah
      path.cubicTo(
        cx - w * 0.72, cy + h * 0.65,
        cx - w * 0.95, cy + h * 0.35,
        cx - w * 0.98, cy + h * 0.05,
      );

      // Lengkungan sayap kiri atas (bulat melengkung keluar)
      path.cubicTo(
        cx - w * 1.02, cy - h * 0.30,
        cx - w * 0.75, cy - h * 0.68,
        cx - w * 0.45, cy - h * 0.78,
      );

      // Kembali ke titik awal atas
      path.cubicTo(
        cx - w * 0.30, cy - h * 0.85,
        cx - w * 0.22, cy - h * 0.88,
        cx - w * 0.15, cy - h * 0.90,
      );
      path.close();

      canvas.drawPath(path, paint);

      if (strokeAlpha > 0.0) {
        final strokePaint = Paint()
          ..color = const Color(0xFFD4A855).withValues(alpha: strokeAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawPath(path, strokePaint);
      }
    }

    // 1. Layer Dasar (Luar): Maroon & Cream lembut
    drawMangaFluidBlob(
      scale: 1.08,
      colors: [
        const Color(0xFF4A0A1C).withValues(alpha: 0.85),
        const Color(0xFF7B1030).withValues(alpha: 0.75),
        const Color(0xFFFDF7F5).withValues(alpha: 0.25),
      ],
      stops: const [0.0, 0.65, 1.0],
      strokeAlpha: 0.35,
    );

    // 2. Layer Tengah: Glowing Maroon ke Emas
    drawMangaFluidBlob(
      scale: 0.92,
      colors: [
        const Color(0xFF9E1B40).withValues(alpha: 0.92),
        const Color(0xFFD4A855).withValues(alpha: 0.65),
        const Color(0xFFFDF7F5).withValues(alpha: 0.40),
      ],
      stops: const [0.0, 0.70, 1.0],
      strokeAlpha: 0.50,
    );

    // 3. Layer Inti (Atas): Highlight Emas & Cream
    drawMangaFluidBlob(
      scale: 0.76,
      colors: [
        const Color(0xFFD4A855).withValues(alpha: 0.90),
        const Color(0xFFFDF7F5).withValues(alpha: 0.75),
        const Color(0xFF9E1B40).withValues(alpha: 0.45),
      ],
      stops: const [0.0, 0.60, 1.0],
      strokeAlpha: 0.75,
    );

    // 4. Aksen 3 titik kecil melengkung di kanan bawah (seperti di referensi manga blob)
    final dotPaint = Paint()
      ..color = const Color(0xFFD4A855).withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(Offset(cx + size.width * 0.38, cy + size.height * 0.32), 3.2, dotPaint);
    canvas.drawCircle(Offset(cx + size.width * 0.43, cy + size.height * 0.36), 2.5, dotPaint);
    canvas.drawCircle(Offset(cx + size.width * 0.40, cy + size.height * 0.42), 2.0, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
