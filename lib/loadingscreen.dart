import 'dart:async';
import 'package:flutter/material.dart';

/// Skeleton loading page ALIVE sebelum masuk ke Dashboard.
class LoadingScreen extends StatefulWidget {
  final Widget? nextScreen;
  final Duration duration;

  const LoadingScreen({
    super.key,
    this.nextScreen,
    this.duration = const Duration(seconds: 2),
  });

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;
  Timer? _navTimer;

  static const Color _bg = Color(0xFFFDF7F5);
  static const Color _maroon = Color(0xFF7B1030);

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    if (widget.nextScreen != null) {
      _navTimer = Timer(widget.duration, () {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, anim, secAnim) => widget.nextScreen!,
            transitionsBuilder: (context, animation, secAnim, child) =>
                FadeTransition(opacity: animation, child: child),
            transitionDuration: const Duration(milliseconds: 400),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _shimmerController.dispose();
    super.dispose();
  }

  Widget _skeletonBox({
    double? width,
    required double height,
    double radius = 14,
  }) {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final slide = _shimmerController.value * 2 - 0.5;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment(slide - 1, -0.3),
              end: Alignment(slide + 1, 0.3),
              colors: const [
                Color(0xFFEBE1DF),
                Color(0xFFF7F0EE),
                Color(0xFFEBE1DF),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _maroon,
        elevation: 0,
        title: _skeletonBox(width: 140, height: 18, radius: 8),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _skeletonBox(width: 72, height: 24, radius: 12),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Plant mood / expression hero card skeleton
              _skeletonBox(height: 190, radius: 20),
              const SizedBox(height: 16),

              // Section title
              _skeletonBox(width: 160, height: 16, radius: 8),
              const SizedBox(height: 12),

              // 2x3 sensor cards grid skeleton
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 6,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.45,
                ),
                itemBuilder: (context, index) => _skeletonBox(height: 96, radius: 16),
              ),
              const SizedBox(height: 16),

              // Actuator summary bar skeleton
              _skeletonBox(height: 68, radius: 16),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        color: Colors.white,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(
            5,
            (_) => _skeletonBox(width: 36, height: 28, radius: 10),
          ),
        ),
      ),
    );
  }
}
