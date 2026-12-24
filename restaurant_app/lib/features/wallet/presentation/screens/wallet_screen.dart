import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../providers/wallet_provider.dart';
import '../widgets/payout_summary_card.dart';
import 'bank_account_screen.dart';
import 'payout_ledger_screen.dart';

/// Wallet & Payouts: this month's payout, the payout bank account and the payout ledger.
/// The mock's "Wallet Balance" and "Payout Settings" are left out on purpose: Garuda has no
/// payout system, so there is no balance to show and nothing to configure.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  void _openLedger(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PayoutLedgerScreen()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bank = ref.watch(bankAccountProvider);
    final bankSubtitle = bank.when(
      data: (a) => a == null ? 'Add bank account' : a.maskedNumber,
      loading: () => 'Loading…',
      error: (_, _) => "Couldn't load your bank account",
    );

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Wallet & Payouts'),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(earningsProvider(EarningsPeriod.month));
          ref.invalidate(bankAccountProvider);
          await ref.read(bankAccountProvider.future).catchError((_) => null);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            PayoutSummaryCard(onViewHistory: () => _openLedger(context)),
            const SizedBox(height: 16),
            MenuCard(
              children: [
                MenuRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank Details',
                  subtitle: bankSubtitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BankAccountScreen(),
                    ),
                  ),
                ),
                MenuRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'Transactions',
                  subtitle: 'Payout for each delivered order',
                  onTap: () => _openLedger(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Payout is your food sales minus Garuda commission, counted for delivered orders. '
              'Delivery fees go to the rider.',
              style: AppTextStyles.caption,
            ),
          ],
        ),
      ),
    );
  }
}
