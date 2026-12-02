import 'package:flutter/material.dart';
import 'expecto_decorations.dart';

/// Loading screen ALIVE (Aquaponics Life Intelligence & Vegetation Expression)
///
/// Cara pakai:
///   home: LoadingScreen(nextScreen: const HomePage()),
class LoadingScreen extends StatefulWidget {
  /// Halaman tujuan setelah loading selesai (opsional).
  final Widget? nextScreen;

  /// Lama loading.
  final Duration duration;

  const LoadingScreen({
    super.key,
    this.nextScreen,
    this.duration = const Duration(seconds: 4),
  });

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const Color _gold = Color(0xFFD4A855);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..forward();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && widget.nextScreen != null) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, anim, secAnim) => widget.nextScreen!,
            transitionsBuilder: (context, animation, secAnim, child) =>
                FadeTransition(opacity: animation, child: child),
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF9E1B40), Color(0xFF7B1030), Color(0xFF4A0A1C)],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(
                painter: ExpectoBackgroundPainter(),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 4),
                  _buildLogoHeader(),
                  const Spacer(flex: 4),
                  _buildProgress(size.width * 0.4),
                  const Spacer(flex: 3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoHeader() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo Lino
            Flexible(
              child: Image.asset(
                'assets/images/logo_lino.png',
                height: 85,
                fit: BoxFit.contain,
                errorBuilder: (c, e, s) => const Icon(Icons.hub, size: 50, color: Colors.white),
              ),
            ),
            Container(
              height: 75,
              width: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              color: _gold.withValues(alpha: 0.6),
            ),
            // Logo Alive di dalam lingkaran putih bersih
            Container(
              width: 115,
              height: 115,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: _gold, width: 2.0),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Image.asset(
                  'assets/images/logo_alive.png',
                  height: 96,
                  fit: BoxFit.contain,
                  errorBuilder: (c, e, s) => const Icon(Icons.eco, size: 60, color: Color(0xFF7B1030)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'ALIVE',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: 5,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 50,
          height: 2.5,
          decoration: BoxDecoration(
            color: _gold,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Aquaponics Life Intelligence & Vegetation Expression',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildProgress(double barWidth) {
    return Column(
      children: [
        Container(
          width: barWidth,
          height: 18,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.black.withValues(alpha: 0.25),
            border: Border.all(color: _gold.withValues(alpha: 0.6), width: 1.5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) => Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: _controller.value,
                  heightFactor: 1,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [_gold, Color(0xFFFFE082)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Wait Please..',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}
