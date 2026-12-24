import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/wallet_model.dart';

/// "Paid on 22 Dec 2026 · UTR123" or "Unpaid": how a statement stands.
String statementStatus(PayoutStatementModel statement) {
  final paid = statement.paidAt;
  if (paid == null) return 'Unpaid';
  final ref = statement.reference;
  final on = 'Paid on ${Formatters.date(paid)}';
  return ref == null ? on : '$on · $ref';
}

/// "Week ending 20 Dec 2026" (the statement's Sunday).
String statementWeek(PayoutStatementModel statement) {
  final week = statement.weekEnding;
  return week == null
      ? 'Weekly statement'
      : 'Week ending ${Formatters.date(week)}';
}

/// One weekly statement row on Wallet & Payouts; tapping opens its detail (#112).
class StatementTile extends StatelessWidget {
  final PayoutStatementModel statement;
  final VoidCallback onTap;

  const StatementTile({
    super.key,
    required this.statement,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final paid = statement.isPaid;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              paid
                  ? Icons.check_circle_outline_rounded
                  : Icons.schedule_rounded,
              color: paid ? AppColors.success : AppColors.warning,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statementWeek(statement),
                    style: AppTextStyles.labelLarge,
                  ),
                  Text(
                    statementStatus(statement),
                    style: AppTextStyles.caption.copyWith(
                      color: paid ? AppColors.success : AppColors.warning,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              Formatters.currency(statement.amount),
              style: AppTextStyles.labelLarge,
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
