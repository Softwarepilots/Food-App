import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/legal_documents.dart';

/// Account → Terms & policies: every customer policy, each opening its own page.
class LegalCenterScreen extends StatelessWidget {
  const LegalCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms & policies')),
      body: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: customerPolicies.length,
        separatorBuilder: (_, _) =>
            const Divider(color: AppColors.divider, height: 1),
        itemBuilder: (context, index) {
          final doc = customerPolicies[index];
          return ListTile(
            leading: const Icon(
              Icons.description_outlined,
              color: AppColors.primary,
            ),
            title: Text(doc.title, style: AppTextStyles.bodyLarge),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
            onTap: () => context.push(RoutePaths.legalPage(doc.id)),
          );
        },
      ),
    );
  }
}
