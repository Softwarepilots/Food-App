import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';

/// Contact Support (Profile and Settings). The partner app has no url_launcher, so it
/// shows the helpline with a copy button instead of opening the dialer.
Future<void> showSupportContactSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.headset_mic_rounded,
              size: 40,
              color: AppColors.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'Garuda Partner Support',
              textAlign: TextAlign.center,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Call us for help with orders, payouts or your account.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            SelectableText(
              AppConstants.supportPhoneDisplay,
              key: const Key('support-phone'),
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSmall.copyWith(
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Copy number',
              icon: Icons.copy_rounded,
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: AppConstants.supportPhone),
                );
                if (!sheetContext.mounted) return;
                Navigator.of(sheetContext).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Support number copied')),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
