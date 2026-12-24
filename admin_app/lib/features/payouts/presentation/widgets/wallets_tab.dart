import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/debouncer.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/payout_models.dart';
import '../providers/payouts_provider.dart';
import 'payout_details.dart';
import 'payout_shared_widgets.dart';
import 'wallet_entry_dialog.dart';

/// Wallets (#113): every restaurant's or rider's balance, with cash deposits and adjustments (#114).
class WalletsTab extends ConsumerStatefulWidget {
  const WalletsTab({super.key});

  @override
  ConsumerState<WalletsTab> createState() => _WalletsTabState();
}

class _WalletsTabState extends ConsumerState<WalletsTab> {
  final _searchController = TextEditingController();
  final _debouncer = Debouncer(delay: const Duration(milliseconds: 400));

  @override
  void dispose() {
    _searchController.dispose();
    _debouncer.dispose();
    super.dispose();
  }

  Future<void> _openEntry(WalletBalanceModel row, WalletEntryKind kind) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => WalletEntryDialog(row: row, kind: kind),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              kind == WalletEntryKind.cashDeposit
                  ? 'Cash deposit recorded for ${row.name}.'
                  : 'Adjustment saved for ${row.name}.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletBalancesProvider);
    final notifier = ref.read(walletBalancesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 20,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<WalletParty>(
              segments: [
                for (final party in WalletParty.values)
                  ButtonSegment(value: party, label: Text(party.pluralLabel)),
              ],
              selected: {state.party},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  notifier.setParty(selection.first),
            ),
            SizedBox(
              width: 320,
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search by name or phone',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                ),
                onChanged: (value) =>
                    _debouncer(() => notifier.setSearch(value.trim())),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Green: Garuda owes them. Red: they owe Garuda (riders: cash collected on COD orders).',
          style: AppTextStyles.bodySmall,
        ),
        const SizedBox(height: 16),
        _buildBody(state),
        PagerRow(
          page: state.page,
          hasMore: state.hasMore,
          isLoading: state.isLoading,
          onPage: notifier.goToPage,
        ),
      ],
    );
  }

  Widget _buildBody(WalletBalancesState state) {
    if (state.isLoading && state.rows.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.rows.isEmpty) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(walletBalancesProvider.notifier).refresh(),
      );
    }
    if (state.rows.isEmpty) {
      return EmptyView(
        title: 'No wallets',
        message: state.search.isEmpty
            ? 'No ${state.party.pluralLabel.toLowerCase()} yet.'
            : 'Nothing matches this search.',
        icon: Icons.account_balance_wallet_outlined,
      );
    }
    final isRider = state.party == WalletParty.rider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.isLoading) const LinearProgressIndicator(minHeight: 2),
        if (state.failure != null) FormErrorLine(state.failure!.message),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            dataRowMinHeight: 56,
            dataRowMaxHeight: 72,
            columns: const [
              DataColumn(label: Text('Name')),
              DataColumn(label: Text('Phone')),
              DataColumn(label: Text('Balance')),
              DataColumn(label: Text('Payout details')),
              DataColumn(label: Text('Actions')),
            ],
            rows: [
              for (final row in state.rows)
                DataRow(
                  cells: [
                    DataCell(Text(row.name.isEmpty ? '—' : row.name)),
                    DataCell(Text(row.phone ?? '—')),
                    DataCell(BalanceText(balance: row.balance)),
                    DataCell(WalletPayoutSummary(row: row)),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isRider)
                            TextButton(
                              onPressed: () =>
                                  _openEntry(row, WalletEntryKind.cashDeposit),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.success,
                              ),
                              child: const Text('Record cash deposit'),
                            ),
                          TextButton(
                            onPressed: () =>
                                _openEntry(row, WalletEntryKind.adjustment),
                            child: const Text('Adjustment'),
                          ),
                        ],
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
