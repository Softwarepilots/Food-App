import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/partner_app_bar.dart';

/// Support: hands off to the phone's own apps (WhatsApp, dialer), so there is no support
/// backend to build or keep running. Same approach as the Garuda Pilot app's Support tab.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  /// wa.me wants the number as digits only (country code, no "+" or spaces).
  static Uri whatsAppUri() => Uri.parse(
    'https://wa.me/${AppConstants.supportPhone.replaceAll(RegExp(r'[^0-9]'), '')}',
  );

  static Uri callUri() => Uri(scheme: 'tel', path: AppConstants.supportPhone);

  /// Opens [uri] outside the app; when nothing can (no WhatsApp, a tablet without a
  /// dialer), shows the number so the owner can still reach support.
  static Future<void> open(BuildContext context, Uri uri, String what) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Could not open $what. Call ${AppConstants.supportPhoneDisplay}.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const PartnerAppBar(title: 'Support'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Center(
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  color: AppColors.chipBackground,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.secondary, width: 3),
                ),
                child: const Icon(
                  Icons.support_agent_rounded,
                  size: 96,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "We're here to help!",
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Get quick support for your restaurant.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              key: const Key('support-chat'),
              onPressed: () => open(context, whatsAppUri(), 'WhatsApp'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.primaryDeep,
                textStyle: AppTextStyles.button,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.chat_rounded),
              label: const Text('Chat with Us'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('support-call'),
              onPressed: () => open(context, callUri(), 'the dialer'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                textStyle: AppTextStyles.button,
                minimumSize: const Size.fromHeight(52),
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.call_rounded),
              label: const Text('Call Support'),
            ),
            const SizedBox(height: 16),
            Text(
              AppConstants.supportPhoneDisplay,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption,
            ),
          ],
        ),
      ),
    );
  }
}
