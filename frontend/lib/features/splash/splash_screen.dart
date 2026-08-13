import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  // A vibrant palette for dynamic dot coloring
  final List<Color> _palette = const [
    Colors.cyanAccent,
    Colors.lightBlueAccent,
    Colors.purpleAccent,
    Colors.tealAccent,
    Colors.amberAccent,
    Colors.pinkAccent,
  ];

  @override
  void initState() {
    super.initState();
    // Repeating animation loop for continuous motion
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF00A3E0), // Bright cyan/blue top
              Color(0xFF0A2540), // Deep navy blue bottom
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(flex: 3),

              // Brand Icon
              const Icon(
                Icons.show_chart_rounded,
                size: 72,
                color: Colors.white70,
              ),

              const SizedBox(height: 24),

              // Title
              const Text(
                'GuardianSync',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),

              const SizedBox(height: 12),

              // Subtitle
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32.0),
                child: Text(
                  'Your Silent Companion. Always Watching.\nAlways Caring.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white70,
                    height: 1.4,
                  ),
                ),
              ),

              const SizedBox(height: 40),

              // 🌟 Animated Dots Loader
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (index) {
                      // Wave offset for synchronized bouncing
                      final double offset = index * 0.2;
                      final double progress = (_controller.value + offset) % 1.0;

                      // Scale oscillation (bounce effect)
                      final double scale = 0.8 + (0.4 * (1.0 - (progress - 0.5).abs() * 2));

                      // Color progression across palette
                      final int colorIndex =
                          ((_controller.value * 6) + index).floor() % _palette.length;
                      final Color dotColor = _palette[colorIndex];

                      return Transform.scale(
                        scale: scale,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6.0),
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dotColor,
                            boxShadow: [
                              BoxShadow(
                                color: dotColor.withValues(alpha: 0.6),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),

              const Spacer(flex: 3),

              // Bottom Tagline
              const Text(
                'PREMIUM PROACTIVE SECURITY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white38,
                  letterSpacing: 1.5,
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}