import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../data/models/wallet_model.dart';
import '../providers/wallet_provider.dart';
import '../widgets/statement_tile.dart';
import '../widgets/wallet_entry_tile.dart';

/// Statement (#112): one week's payout, whether Garuda has paid it (date + UPI/bank
/// reference) and the wallet entries it adds up.
class StatementDetailScreen extends ConsumerWidget {
  final String statementId;

  const StatementDetailScreen({super.key, required this.statementId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = statementProvider(statementId);
    final statement = ref.watch(provider);

    final Widget body;
    if (statement.isLoading && !statement.hasValue) {
      body = const LoadingIndicator();
    } else if (statement.hasError && !statement.hasValue) {
      body = ErrorView(
        failure: Failure.fromException(statement.error!),
        onRetry: () => ref.invalidate(provider),
      );
    } else {
      final s = statement.requireValue;
      body = RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(provider);
          await ref.read(provider.future).catchError((_) => s);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _StatementHeader(statement: s),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'Included in this statement',
                style: AppTextStyles.titleMedium,
              ),
            ),
            if (s.entries.isEmpty)
              Text(
                'No entries to show.',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              )
            else
              MenuCard(
                children: [
                  for (final e in s.entries) WalletEntryTile(entry: e),
                ],
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Statement'),
      body: body,
    );
  }
}

class _StatementHeader extends StatelessWidget {
  final PayoutStatementModel statement;

  const _StatementHeader({required this.statement});

  @override
  Widget build(BuildContext context) {
    final paid = statement.isPaid;
    final created = statement.createdAt;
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
          Text(statementWeek(statement), style: AppTextStyles.titleMedium),
          const SizedBox(height: 4),
          Text(
            Formatters.currency(statement.amount),
            key: const Key('statement-amount'),
            style: AppTextStyles.headlineLarge,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                paid
                    ? Icons.check_circle_outline_rounded
                    : Icons.schedule_rounded,
                size: 18,
                color: paid ? AppColors.success : AppColors.warning,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  statementStatus(statement),
                  key: const Key('statement-status'),
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: paid ? AppColors.success : AppColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            paid
                ? 'Garuda has transferred this amount to your UPI ID or bank account. '
                      'Quote the reference if you need to check it with your bank.'
                : 'Garuda will transfer this amount to your UPI ID or bank account.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (created != null) ...[
            const SizedBox(height: 8),
            Text(
              'Created ${Formatters.date(created)}',
              style: AppTextStyles.caption,
            ),
          ],
        ],
      ),
    );
  }
}
