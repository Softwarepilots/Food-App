import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// The cream "Restaurant Login" card from the Partner login design, with its gold rim.
class PartnerLoginCard extends StatelessWidget {
  final Widget child;

  const PartnerLoginCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: AppColors.secondary, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.4),
            blurRadius: 18,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A thin gold line on both sides of [child] ("Restaurant Login", "OR").
class GoldDivided extends StatelessWidget {
  final Widget child;

  const GoldDivided({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Container(
        height: 1,
        color: AppColors.secondary.withValues(alpha: 0.6),
      ),
    );
    return Row(
      children: [
        line,
        // Flexible so a long heading shrinks the gold lines instead of overflowing.
        Flexible(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: child,
          ),
        ),
        line,
      ],
    );
  }
}

/// Mobile / Email pill toggle inside the cream card: the design shows mobile only, and
/// owners who signed up with an email keep that option.
class LoginMethodSwitch extends StatelessWidget {
  final bool useEmail;
  final ValueChanged<bool> onChanged;

  const LoginMethodSwitch({
    super.key,
    required this.useEmail,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget option(
      String label,
      IconData icon,
      bool selected,
      bool value,
    ) => Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryDark : null,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? AppColors.secondary : AppColors.primaryDark,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: selected ? AppColors.surface : AppColors.primaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          option('Mobile', Icons.phone_iphone_rounded, !useEmail, false),
          option('Email', Icons.alternate_email_rounded, useEmail, true),
        ],
      ),
    );
  }
}

/// White pill field on the cream card (dark text), used by the mobile and email forms.
InputDecoration creamFieldDecoration({
  required String hint,
  required IconData icon,
  String? prefixText,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.bodyLarge.copyWith(color: AppColors.textSecondary),
    counterText: '',
    filled: true,
    fillColor: AppColors.surface,
    prefixIcon: Icon(icon, color: AppColors.primary),
    prefixText: prefixText,
    prefixStyle: AppTextStyles.titleMedium.copyWith(
      color: AppColors.textPrimary,
    ),
    suffixIcon: suffix,
    enabledBorder: border(AppColors.divider),
    focusedBorder: border(AppColors.secondary, 1.6),
    errorBorder: border(AppColors.error),
    focusedErrorBorder: border(AppColors.error, 1.6),
  );
}

/// The three promises under the card: Manage Orders in Real-Time, Track Growth with
/// Insights, Reliable & Secure Platform. Gold icons, white text, gold dividers between them.
class PartnerPromisesRow extends StatelessWidget {
  const PartnerPromisesRow({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String text) => Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.secondary, size: 30),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.surface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final divider = Container(
      width: 1,
      height: 64,
      color: AppColors.secondary.withValues(alpha: 0.6),
    );
    return Row(
      children: [
        item(Icons.storefront_rounded, 'Manage Orders\nin Real-Time'),
        divider,
        item(Icons.insights_rounded, 'Track Growth\nwith Insights'),
        divider,
        item(Icons.verified_user_rounded, 'Reliable & Secure\nPlatform'),
      ],
    );
  }
}
