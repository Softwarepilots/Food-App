import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/payout_models.dart';
import '../providers/payouts_provider.dart';
import 'mark_paid_dialog.dart';
import 'payout_details.dart';
import 'payout_shared_widgets.dart';

/// Statements (#115): weekly payouts owed to restaurants and riders. Create last week's (#116),
/// mark one paid after paying outside the app (#117) and download them as CSV (#118).
class StatementsTab extends ConsumerWidget {
  const StatementsTab({super.key});

  /// Replaces any visible SnackBar, so the newest result shows straight away.
  void _snack(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _generate(BuildContext context, WidgetRef ref) async {
    try {
      final created = await ref
          .read(payoutStatementsProvider.notifier)
          .generate();
      if (!context.mounted) return;
      _snack(
        context,
        created == 0
            ? 'No new statements: last week\'s already exist, or nobody is owed money.'
            : 'Created $created statement${created == 1 ? '' : 's'} for last week.',
      );
    } catch (e) {
      if (context.mounted) _snack(context, Failure.fromException(e).message);
    }
  }

  Future<void> _download(BuildContext context, WidgetRef ref) async {
    try {
      final fileName = await ref
          .read(payoutStatementsProvider.notifier)
          .downloadCsv();
      if (context.mounted) _snack(context, 'Saved $fileName.');
    } catch (e) {
      if (context.mounted) _snack(context, Failure.fromException(e).message);
    }
  }

  Future<void> _markPaid(
    BuildContext context,
    PayoutStatementModel statement,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MarkPaidDialog(statement: statement),
    );
    if (saved == true && context.mounted) {
      _snack(context, 'Marked ${statement.name}\'s statement as paid.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(payoutStatementsProvider);
    final notifier = ref.read(payoutStatementsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 20,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<String>(
              segments: [
                for (final status in statementStatusFilters)
                  ButtonSegment(
                    value: status,
                    label: Text(statementStatusLabel(status)),
                  ),
              ],
              selected: {state.status},
              showSelectedIcon: false,
              onSelectionChanged: (s) => notifier.setStatus(s.first),
            ),
            DropdownButton<WalletParty?>(
              value: state.party,
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Restaurants & riders'),
                ),
                for (final party in WalletParty.values)
                  DropdownMenuItem(
                    value: party,
                    child: Text(party.pluralLabel),
                  ),
              ],
              onChanged: notifier.setParty,
            ),
            // The theme's buttons have an infinite minimum width, so each gets a fixed one.
            SizedBox(
              width: 270,
              child: AppButton(
                label: 'Download CSV',
                icon: Icons.download_outlined,
                variant: AppButtonVariant.outlined,
                isLoading: state.isExporting,
                onPressed: () => _download(context, ref),
              ),
            ),
            Tooltip(
              message:
                  'Create last week\'s statements now. Safe to run twice: nothing is duplicated.',
              child: SizedBox(
                width: 340,
                child: AppButton(
                  label: 'Create statements',
                  icon: Icons.playlist_add_check,
                  isLoading: state.isGenerating,
                  onPressed: () => _generate(context, ref),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Statements are created every Monday morning for the week before. Pay each one by UPI or '
          'bank transfer, then mark it paid with the transaction reference.',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 16),
        _buildBody(context, ref, state),
        PagerRow(
          page: state.page,
          hasMore: state.hasMore,
          isLoading: state.isLoading,
          onPage: notifier.goToPage,
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    PayoutStatementsState state,
  ) {
    if (state.isLoading && state.statements.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.statements.isEmpty) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(payoutStatementsProvider.notifier).refresh(),
      );
    }
    if (state.statements.isEmpty) {
      return EmptyView(
        title: 'No statements',
        message: state.status == 'unpaid'
            ? 'Nothing is waiting to be paid.'
            : 'No statements match this filter.',
        icon: Icons.receipt_long_outlined,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.isLoading) const LinearProgressIndicator(minHeight: 2),
        if (state.failure != null) FormErrorLine(state.failure!.message),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            dataRowMinHeight: 56,
            dataRowMaxHeight: 84,
            columns: const [
              DataColumn(label: Text('Week ending')),
              DataColumn(label: Text('Name')),
              DataColumn(label: Text('Amount')),
              DataColumn(label: Text('Pay to')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Action')),
            ],
            rows: [
              for (final s in state.statements)
                DataRow(
                  cells: [
                    DataCell(Text(Formatters.date(s.weekEnding))),
                    DataCell(
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(s.name.isEmpty ? '—' : s.name),
                          Text(s.party.label, style: AppTextStyles.caption),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        Formatters.currency(s.amount),
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    DataCell(PayoutDetails(payoutTo: s.payoutTo)),
                    DataCell(_StatusCell(statement: s)),
                    DataCell(
                      s.isPaid
                          ? const SizedBox.shrink()
                          : TextButton(
                              onPressed: () => _markPaid(context, s),
                              child: const Text('Mark paid'),
                            ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusCell extends StatelessWidget {
  final PayoutStatementModel statement;

  const _StatusCell({required this.statement});

  @override
  Widget build(BuildContext context) {
    final paidAt = statement.paidAt;
    final color = paidAt != null ? AppColors.success : AppColors.warning;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            paidAt != null ? 'Paid ${Formatters.date(paidAt)}' : 'Unpaid',
            style: AppTextStyles.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (statement.reference != null)
          Text('Ref ${statement.reference}', style: AppTextStyles.caption),
      ],
    );
  }
}
