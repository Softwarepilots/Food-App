import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The splash's gold "Loading..." bar. It fills over [AppConstants.splashMinDuration] (the
/// shortest time the splash stays up), then eases towards full without reaching it, since
/// restoring the session can take a little longer and the router leaves on its own.
class SplashLoadingBar extends StatefulWidget {
  final double width;

  const SplashLoadingBar({super.key, this.width = 240});

  @override
  State<SplashLoadingBar> createState() => _SplashLoadingBarState();
}

class _SplashLoadingBarState extends State<SplashLoadingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppConstants.splashMinDuration,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const height = 14.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: widget.width,
          height: height,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height),
            border: Border.all(color: AppColors.secondary, width: 1.5),
            color: AppColors.primaryDeep.withValues(alpha: 0.6),
            boxShadow: [
              BoxShadow(
                color: AppColors.secondary.withValues(alpha: 0.35),
                blurRadius: 12,
              ),
            ],
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final progress =
                  0.08 +
                  0.87 * Curves.easeOutCubic.transform(_controller.value);
              return Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(height),
                      gradient: const LinearGradient(
                        colors: [AppColors.secondaryDark, AppColors.secondary],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Loading...',
          style: AppTextStyles.titleMedium.copyWith(
            color: AppColors.surface,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
