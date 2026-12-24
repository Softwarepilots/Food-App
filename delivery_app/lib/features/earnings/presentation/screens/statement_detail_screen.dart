import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/models/wallet_model.dart';
import '../providers/wallet_provider.dart';
import '../widgets/wallet_display.dart';
import '../widgets/wallet_tiles.dart';

/// One weekly payout statement (#112): its total, whether Garuda has paid it (with the
/// UPI/bank reference) and the entries it settles.
class StatementDetailScreen extends ConsumerWidget {
  final String statementId;

  const StatementDetailScreen({super.key, required this.statementId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = statementProvider(statementId);
    final async = ref.watch(provider);

    final Widget body;
    if (async.hasValue) {
      body = _StatementBody(statement: async.value!);
    } else if (async.hasError) {
      body = ErrorView(
        failure: Failure.fromException(async.error!),
        onRetry: () => ref.invalidate(provider),
      );
    } else {
      body = const LoadingIndicator();
    }

    return Scaffold(
      appBar: const PilotAppBar(title: 'Statement'),
      body: body,
    );
  }
}

class _StatementBody extends StatelessWidget {
  final PayoutStatementModel statement;

  const _StatementBody({required this.statement});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                WalletDisplay.weekEnding(statement),
                style: AppTextStyles.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                Formatters.currency(statement.amount),
                style: AppTextStyles.headlineSmall.copyWith(
                  color: AppColors.primaryDeep,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    statement.isPaid
                        ? Icons.check_circle_rounded
                        : Icons.schedule_rounded,
                    size: 18,
                    color: statement.isPaid
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      WalletDisplay.statementStatus(statement),
                      key: const Key('statement-status'),
                      style: AppTextStyles.bodyMedium,
                    ),
                  ),
                ],
              ),
              if (!statement.isPaid) ...[
                const SizedBox(height: 4),
                Text(
                  'Garuda pays this to your UPI ID or bank account.',
                  style: AppTextStyles.caption,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Entries', style: AppTextStyles.titleMedium),
        const SizedBox(height: 8),
        if (statement.entries.isEmpty)
          const EmptyView(
            icon: Icons.receipt_long_outlined,
            title: 'No entries',
          )
        else
          MenuCard(
            children: [
              for (final e in statement.entries) WalletEntryTile(entry: e),
            ],
          ),
      ],
    );
  }
}
