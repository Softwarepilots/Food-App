import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/pilot_app_bar.dart';

/// Terms & Conditions / Privacy Policy. Opened with Navigator.push from Settings (they
/// have no deep link, so they need no route).
// ponytail: placeholder text. Replace both pages with the legal-approved Garuda Pilot
// terms and privacy policy (or open their hosted URLs) before launch.
class LegalPageScreen extends StatelessWidget {
  final String title;
  final List<(String, String)> sections;

  const LegalPageScreen({
    super.key,
    required this.title,
    required this.sections,
  });

  const LegalPageScreen.terms({super.key})
    : title = 'Terms & Conditions',
      sections = const [
        (
          'Using ${AppConstants.appName}',
          'The app lets verified delivery partners receive and deliver Garuda food orders. '
              'You must keep your documents, vehicle details and bank account accurate.',
        ),
        (
          'Deliveries',
          'Deliver accepted orders safely and on time, follow traffic laws, and treat customers '
              'and restaurant staff with respect.',
        ),
        (
          'Earnings',
          'You earn the delivery fee of each delivered order, paid to your registered bank account.',
        ),
        (
          'Account',
          'Garuda may suspend accounts that break these terms or misuse the platform.',
        ),
      ];

  const LegalPageScreen.privacy({super.key})
    : title = 'Privacy Policy',
      sections = const [
        (
          'What we collect',
          'Your name, phone number, gender, identity and licence documents, vehicle and bank details, '
              'and your location while you are delivering an order.',
        ),
        (
          'Why we use it',
          'To verify you, assign and track deliveries, pay your earnings and provide support.',
        ),
        (
          'Who sees it',
          'Customers see your name and live location only for their own order. Your documents and '
              'bank details are seen only by Garuda staff.',
        ),
        (
          'Your choices',
          'Contact support to update your details or close your account.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PilotAppBar(title: title),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final (heading, text) in sections) ...[
            Text(
              heading,
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(text, style: AppTextStyles.bodyMedium),
            const SizedBox(height: 18),
          ],
          Text(
            'This is a summary for the app preview. The full, legally approved text will replace it.',
            style: AppTextStyles.caption,
          ),
        ],
      ),
    );
  }
}
