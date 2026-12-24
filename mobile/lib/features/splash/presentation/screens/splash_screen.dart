import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../widgets/splash_loading_bar.dart';

/// Shown while [AuthNotifier] restores the session from secure storage.
/// The router's redirect logic (which watches auth state) navigates away
/// automatically once the check completes — this screen has no logic of
/// its own beyond branding.
///
/// The artwork (`assets/images/splash.jpg`) is the full splash design minus its
/// loading bar, which is drawn live underneath by [SplashLoadingBar]. The image is
/// cropped to fill the space, shifted right so the "Good Food... Good Mood..." line
/// stays on screen on narrow phones.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primaryDeep,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/images/splash.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.35, -1),
                  ),
                  // Fades the bottom of the artwork into the bar's background, so there's no seam.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, AppColors.primaryDeep],
                        stops: [0.88, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 12, 24, bottomInset + 20),
              child: const SplashLoadingBar(),
            ),
          ],
        ),
      ),
    );
  }
}
