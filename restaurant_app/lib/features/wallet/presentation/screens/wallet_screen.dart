import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../../data/models/wallet_model.dart';
import '../providers/wallet_provider.dart';
import '../widgets/payout_summary_card.dart';
import '../widgets/statement_tile.dart';
import '../widgets/wallet_entry_tile.dart';
import 'bank_account_screen.dart';
import 'payout_ledger_screen.dart';

/// Wallet & Payouts (#111): the balance Garuda owes (or is owed), the weekly statements
/// (created every Monday for the previous week, marked paid with the transfer reference),
/// recent wallet activity, the payout bank account / UPI ID and the per-order earnings (#105).
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  void _openOrderEarnings(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PayoutLedgerScreen()));
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(earningsProvider(EarningsPeriod.month));
    ref.invalidate(bankAccountProvider);
    ref.invalidate(upiIdProvider);
    ref.invalidate(walletProvider);
    await ref.read(walletProvider.future).catchError((_) => _emptyWallet);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallet = ref.watch(walletProvider);
    final bank = ref.watch(bankAccountProvider);
    final upi = ref.watch(upiIdProvider).valueOrNull;
    final bankSubtitle = bank.when(
      data: (a) {
        final parts = [?a?.maskedNumber, ?upi];
        return parts.isEmpty ? 'Add bank account or UPI ID' : parts.join(' · ');
      },
      loading: () => 'Loading…',
      error: (_, _) => "Couldn't load your bank account",
    );

    // With the wallet already on screen, a failed refresh is a SnackBar.
    ref.listen(walletProvider, (_, next) {
      if (next.hasError && next.hasValue) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(Failure.fromException(next.error!).message)),
          );
      }
    });

    final Widget body;
    if (wallet.isLoading && !wallet.hasValue) {
      body = const LoadingIndicator();
    } else if (wallet.hasError && !wallet.hasValue) {
      body = ErrorView(
        failure: Failure.fromException(wallet.error!),
        onRetry: () => ref.invalidate(walletProvider),
      );
    } else {
      final w = wallet.requireValue;
      body = RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            PayoutSummaryCard(
              wallet: w,
              onViewEarnings: () => _openOrderEarnings(context),
            ),
            const SizedBox(height: 16),
            MenuCard(
              children: [
                MenuRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank & UPI',
                  subtitle: bankSubtitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BankAccountScreen(),
                    ),
                  ),
                ),
                MenuRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'Order earnings',
                  subtitle: 'What each delivered order earned',
                  onTap: () => _openOrderEarnings(context),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const _SectionTitle('Weekly statements'),
            if (w.statements.isEmpty)
              const _EmptyNote(
                'Your first statement is created on the Monday after your first '
                'delivered order.',
              )
            else
              MenuCard(
                children: [
                  for (final s in w.statements)
                    StatementTile(
                      statement: s,
                      onTap: () =>
                          context.push(RoutePaths.statementDetail(s.id)),
                    ),
                ],
              ),
            const SizedBox(height: 20),
            const _SectionTitle('Recent activity'),
            if (w.recent.isEmpty)
              const _EmptyNote(
                'Each delivered order adds its earning here, and each payout '
                'Garuda makes to you is listed too.',
              )
            else
              MenuCard(
                children: [for (final e in w.recent) WalletEntryTile(entry: e)],
              ),
            const SizedBox(height: 16),
            Text(
              'Earning = sales − commission − GST on commission, for delivered orders. '
              'Delivery fees go to the rider. Garuda pays the previous week every Monday '
              'to your UPI ID or bank account.',
              style: AppTextStyles.caption,
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Wallet & Payouts'),
      body: body,
    );
  }
}

const _emptyWallet = WalletModel(balance: 0, appOwesYou: 0, youOweApp: 0);

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(text, style: AppTextStyles.titleMedium),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  final String text;

  const _EmptyNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Text(
        text,
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}
