import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Common Pilot questions, answered in the app so simple ones don't need a call.
class SupportFaqs extends StatelessWidget {
  const SupportFaqs({super.key});

  static const List<(String, String)> faqs = [
    (
      'How do I go online?',
      'Turn on "Go Online" on the Home screen. You can go online once our team has verified your '
          'documents. Turn on "Go Online Automatically" in Settings to go online whenever you open the app.',
    ),
    (
      'How do I accept an order?',
      'While you are online, new orders near you appear as a New Order Request and under Pending Orders. '
          'Tap Accept to take it; the first Pilot to accept gets the order.',
    ),
    (
      'How much do I earn and when am I paid?',
      'You earn trip pay for every order you deliver, set by the distance of the trip: longer trips pay more. Earnings are paid to the bank account you '
          'added during setup. You can update it from Profile → Bank Account.',
    ),
    (
      'Why am I still "Pending verification"?',
      'Our team checks your ID, driving licence and selfie before you can take orders. This usually '
          'takes a working day. Call support if it takes longer.',
    ),
    (
      'What if an order is cancelled?',
      'If the customer or restaurant cancels before pickup, the order disappears from your list and you '
          'can take another one. If you have already picked it up, contact support before doing anything.',
    ),
    (
      'How do I change my details?',
      'Update your name and gender from Profile → Personal Details. To change your phone number, vehicle, '
          'licence or documents, contact support so we can verify them again.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (question, answer) in faqs)
            Theme(
              // Drops ExpansionTile's default top/bottom divider lines inside the card.
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                iconColor: AppColors.primary,
                collapsedIconColor: AppColors.textSecondary,
                title: Text(question, style: AppTextStyles.labelLarge),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(answer, style: AppTextStyles.bodySmall)],
              ),
            ),
        ],
      ),
    );
  }
}
