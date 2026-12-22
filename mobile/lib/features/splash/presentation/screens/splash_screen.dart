import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../widgets/eagle_intro.dart';

/// Shown while [AuthNotifier] restores the session from secure storage.
/// The router's redirect logic (which watches auth state) navigates away
/// automatically once the check completes — this screen has no logic of
/// its own beyond branding.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 1.1,
            colors: [AppColors.primaryDark, Color(0xFF0A0503), Colors.black],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: Center(child: EagleIntro()),
      ),
    );
  }
}
