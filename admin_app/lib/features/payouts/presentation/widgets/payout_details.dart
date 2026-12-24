import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/payout_models.dart';

/// Where to send a statement's money (#115 `payout_to`): UPI ID and/or the full bank account.
/// Selectable so the admin can copy it into their banking app.
class PayoutDetails extends StatelessWidget {
  final PayoutToModel? payoutTo;

  const PayoutDetails({super.key, required this.payoutTo});

  @override
  Widget build(BuildContext context) {
    final p = payoutTo;
    if (p == null || (p.upiId == null && !p.hasBank)) {
      return Text(
        'No UPI ID or bank account added',
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.warning),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (p.upiId != null)
          SelectableText('UPI: ${p.upiId}', style: AppTextStyles.bodySmall),
        if (p.hasBank) ...[
          SelectableText(
            [
              p.accountHolderName,
              'A/c ${p.accountNumber}',
            ].whereType<String>().join(' · '),
            style: AppTextStyles.bodySmall,
          ),
          SelectableText(
            [
              if (p.ifscCode != null) 'IFSC ${p.ifscCode}',
              ?p.bankName,
            ].join(' · '),
            style: AppTextStyles.caption,
          ),
        ],
      ],
    );
  }
}

/// #113's masked payout details for the Wallets table.
class WalletPayoutSummary extends StatelessWidget {
  final WalletBalanceModel row;

  const WalletPayoutSummary({super.key, required this.row});

  @override
  Widget build(BuildContext context) {
    final bank = row.bank;
    if (row.upiId == null && bank == null) {
      return Text(
        'Not added',
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.warning),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (row.upiId != null)
          Text('UPI: ${row.upiId}', style: AppTextStyles.bodySmall),
        if (bank != null)
          Text(
            '${bank.bankName} ••${bank.accountLast4} · ${bank.ifscCode}',
            style: AppTextStyles.caption,
          ),
      ],
    );
  }
}
