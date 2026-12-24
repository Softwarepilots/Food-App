import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../profile/presentation/providers/partner_provider.dart';

/// Garuda Pilot splash: the rider-and-temple artwork (`assets/images/pilot_splash.jpg`,
/// the design minus its baked-in spinner) with a live spinner and caption under it.
/// The router leaves on its own once the session and rider profile are loaded.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  Widget build(BuildContext context) {
    // #37 failed on the first load (offline, server error): say so and offer Retry,
    // rather than sending the rider to Setup as if they had no profile (N3).
    final profileAsync = ref.watch(myPartnerProfileProvider);
    final loadError = profileAsync.hasError && !profileAsync.hasValue ? profileAsync.error : null;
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
                  Image.asset('assets/images/pilot_splash.jpg', fit: BoxFit.cover, alignment: Alignment.topCenter),
                  // Fades the road into the background behind the spinner, so there's no seam.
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
              child: loadError != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          Failure.fromException(loadError).message,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.surface),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref.read(myPartnerProfileProvider.notifier).refresh(),
                          child: Text('Retry', style: AppTextStyles.labelLarge.copyWith(color: AppColors.secondary)),
                        ),
                      ],
                    )
                  : Column(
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
