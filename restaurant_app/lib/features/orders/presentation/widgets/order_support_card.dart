import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../support/presentation/screens/support_screen.dart';

/// Shown on a delivered or cancelled order. The server masks the other people's numbers
/// once an order is over, so anything left about it goes through Garuda support.
class OrderSupportCard extends StatelessWidget {
  const OrderSupportCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.support_agent_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This order is finished. To reach anyone about it, contact Garuda support.',
              style: AppTextStyles.bodyMedium,
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => launchUrl(SupportScreen.callUri()),
            icon: const Icon(Icons.call_rounded, size: 18),
            label: const Text('Call'),
          ),
        ],
      ),
    );
  }
}
