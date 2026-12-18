import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/file_link_buttons.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/delivery_partner_admin_model.dart';
import '../../data/models/rider_kyc_model.dart';
import '../providers/delivery_partner_admin_provider.dart';

/// Everything a rider gave on Setup, so an admin can compare the ID, licence and selfie
/// before clicking Verify.
class RiderDocumentsDialog extends ConsumerWidget {
  final DeliveryPartnerAdminModel partner;

  const RiderDocumentsDialog({super.key, required this.partner});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kyc = ref.watch(riderKycProvider(partner.id));
    return AlertDialog(
      title: Text('Documents: ${partner.fullName}'),
      content: SizedBox(
        width: 560,
        child: kyc.when(
          loading: () => const SizedBox(height: 160, child: LoadingIndicator()),
          error: (error, _) => SingleChildScrollView(
            child: ErrorView(
              failure: Failure.fromException(error),
              onRetry: () => ref.invalidate(riderKycProvider(partner.id)),
            ),
          ),
          data: (kyc) => SingleChildScrollView(child: _Details(partner: partner, kyc: kyc)),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
    );
  }
}

class _Details extends StatelessWidget {
  final DeliveryPartnerAdminModel partner;
  final RiderKycModel kyc;

  const _Details({required this.partner, required this.kyc});

  Widget _field(String label, String? value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(label, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary)),
        ),
        Expanded(child: SelectableText(value ?? 'Not given', style: AppTextStyles.bodyMedium)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field('Vehicle', '${partner.vehicleType} · ${partner.vehicleNumber}'),
        _field('Licence number', kyc.licenseNumber),
        _field('Bank account', kyc.accountNumber),
        _field('IFSC', kyc.ifscCode),
        const Divider(height: 24),
        if (kyc.documents.isEmpty) Text("This rider hasn't uploaded any documents.", style: muted),
        for (final document in kyc.documents)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.description_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(document.label, style: AppTextStyles.titleMedium),
                      Text([?document.originalFilename, document.sizeLabel].join(' · '), style: muted),
                      FileLinkButtons(fileUrl: document.fileUrl, downloadUrl: document.downloadUrl),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
