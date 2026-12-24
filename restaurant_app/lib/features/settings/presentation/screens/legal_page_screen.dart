import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/partner_app_bar.dart';

/// Terms & Conditions / Privacy Policy. Opened with Navigator.push from Settings (they
/// have no deep link, so they need no route).
// ponytail: placeholder text. Replace both pages with the legal-approved Garuda Partner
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
          'The app lets approved restaurants receive and manage Garuda food orders. '
              'Keep your restaurant details, menu, prices and documents accurate.',
        ),
        (
          'Orders',
          'Accept or decline new orders promptly, prepare them as listed and hand them to the '
              'Garuda rider when ready.',
        ),
        (
          'Payouts',
          'You receive the food value of each delivered order minus Garuda\'s commission at your '
              'agreed rate and the GST on that commission. Garuda pays what it owes you weekly, '
              'every Monday for the previous week, to your UPI ID or bank account; corrections '
              'such as refunds are made as adjustments.',
        ),
        (
          'Account',
          'Garuda may pause restaurants that break these terms or misuse the platform.',
        ),
      ];

  const LegalPageScreen.privacy({super.key})
    : title = 'Privacy Policy',
      sections = const [
        (
          'What we collect',
          'Your name, phone number, restaurant details and location, menu, and compliance '
              'documents (FSSAI, PAN, GSTIN).',
        ),
        (
          'Why we use it',
          'To verify your restaurant, show it to customers, route orders and riders, pay you '
              'and provide support.',
        ),
        (
          'Customer data',
          'You see a customer\'s name, phone and address only to fulfil their order. Do not use '
              'it for anything else.',
        ),
        (
          'Your choices',
          'Contact support to update your details or close your account.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PartnerAppBar(title: title),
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
