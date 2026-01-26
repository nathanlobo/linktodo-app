import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  @override
  void didChangeDependencies() {
    // Precache the logo to avoid jank on first frame
    precacheImage(const AssetImage('assets/icons/linkhub-icon.png'), context);
    super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.95, end: 1.0),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
              builder: (context, scale, child) => Transform.scale(
                scale: scale,
                child: RepaintBoundary(
                  child: Image.asset(
                    'assets/icons/linkhub-icon.png',
                    width: 180,
                    height: 180,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'LinkHub',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 16),
            // A lightweight adaptive indicator minimizes jank
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator.adaptive(strokeWidth: 2.4),
            ),
          ],
        ),
      ),
    );
  }
}
