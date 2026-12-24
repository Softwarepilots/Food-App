import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Garuda Partner splash: the Garuda-over-Karaikal artwork (`assets/images/partner_splash.jpg`,
/// the design minus its baked-in spinner) with a live spinner and caption under it.
/// The router leaves on its own once the session and restaurant are loaded.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primaryDark,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset('assets/images/partner_splash.jpg', fit: BoxFit.cover, alignment: Alignment.topCenter),
                  // Fades the river into the background behind the spinner, so there's no seam.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, AppColors.primaryDark],
                        stops: [0.85, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(32, 8, 32, bottomInset + 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(strokeWidth: 3.5, color: AppColors.secondary),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Loading your delicious journey...',
                    style: AppTextStyles.bodyMedium.copyWith(color: AppColors.surface),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
