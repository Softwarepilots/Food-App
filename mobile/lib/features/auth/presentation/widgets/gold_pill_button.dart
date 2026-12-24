import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The gold pill button from the Welcome and Login designs ("Get Started",
/// "Continue with Mobile Number"). Shows a spinner and ignores taps while [isLoading].
class GoldPillButton extends StatelessWidget {
  final String label;
  final IconData? leadingIcon;
  final bool showChevron;
  final bool isLoading;
  final VoidCallback? onPressed;

  const GoldPillButton({
    super.key,
    required this.label,
    this.leadingIcon,
    this.showChevron = false,
    this.isLoading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final labelStyle = AppTextStyles.button.copyWith(
      color: AppColors.primaryDeep,
      fontWeight: FontWeight.w700,
    );
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.secondary, AppColors.secondaryDark],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.secondary.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: isLoading ? null : onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        if (leadingIcon != null)
                          Icon(
                            leadingIcon,
                            color: AppColors.primaryDeep,
                            size: 24,
                          )
                        else
                          const SizedBox(width: 24),
                        Expanded(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: labelStyle,
                          ),
                        ),
                        if (showChevron)
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.primaryDeep,
                            size: 26,
                          )
                        else
                          const SizedBox(width: 24),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
