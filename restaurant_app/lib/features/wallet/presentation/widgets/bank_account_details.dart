import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/bank_account_model.dart';

/// The saved payout account as #103 returns it: the number is only ever shown masked.
class BankAccountDetails extends StatelessWidget {
  final BankAccountModel account;

  const BankAccountDetails({super.key, required this.account});

  @override
  Widget build(BuildContext context) {
    final updated = account.updatedAt;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_rounded,
                color: AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  account.bankName ?? 'Bank account',
                  style: AppTextStyles.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Line(label: 'Account holder', value: account.accountHolderName),
          _Line(
            label: 'Account number',
            value: account.maskedNumber,
            valueKey: const Key('bank-masked-number'),
          ),
          _Line(label: 'IFSC', value: account.ifscCode),
          if (updated != null) ...[
            const SizedBox(height: 8),
            Text(
              'Last updated ${Formatters.date(updated)}',
              style: AppTextStyles.caption,
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;

  const _Line({required this.label, required this.value, this.valueKey});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            key: valueKey,
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
