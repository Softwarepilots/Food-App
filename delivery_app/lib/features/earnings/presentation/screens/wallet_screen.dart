import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/models/wallet_model.dart';
import '../providers/wallet_provider.dart';
import '../widgets/wallet_balance_card.dart';
import '../widgets/wallet_tiles.dart';

/// Wallet (#110): what Garuda owes the Pilot (trip pay) or the COD cash they hold, recent
/// entries and weekly payout statements. Opened from Earnings and More.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(walletProvider);

    // A failed pull-to-refresh keeps the old wallet on screen and says why.
    ref.listen(walletProvider, (_, next) {
      if (next.hasError && next.hasValue && !next.isLoading) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(Failure.fromException(next.error!).message)),
          );
      }
    });

    Future<void> refresh() async {
      try {
        final _ = await ref.refresh(walletProvider.future);
      } catch (_) {
        // Shown by the listener above (SnackBar) or the ErrorView.
      }
    }

    final Widget body;
    if (async.hasValue) {
      body = _WalletBody(wallet: async.value!);
    } else if (async.hasError) {
      body = _Scrollable(
        child: ErrorView(
          failure: Failure.fromException(async.error!),
          onRetry: () => ref.invalidate(walletProvider),
        ),
      );
    } else {
      body = const LoadingIndicator();
    }

    return Scaffold(
      appBar: const PilotAppBar(title: 'Wallet'),
      body: RefreshIndicator(onRefresh: refresh, child: body),
    );
  }
}

/// Keeps the error view pull-to-refreshable.
class _Scrollable extends StatelessWidget {
  final Widget child;

  const _Scrollable({required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(height: constraints.maxHeight, child: child),
      ),
    );
  }
}

class _WalletBody extends StatelessWidget {
  final WalletModel wallet;

  const _WalletBody({required this.wallet});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        WalletBalanceCard(wallet: wallet),
        const SizedBox(height: 24),
        Text('Weekly statements', style: AppTextStyles.titleMedium),
        const SizedBox(height: 8),
        if (wallet.statements.isEmpty)
          const EmptyView(
            icon: Icons.receipt_long_outlined,
            title: 'No statements yet',
            message:
                "Every Monday, last week's trip pay becomes a statement and is paid to you.",
          )
        else
          MenuCard(
            children: [
              for (final s in wallet.statements)
                StatementTile(
                  statement: s,
                  onTap: () => context.push(RoutePaths.statement(s.id)),
                ),
            ],
          ),
        const SizedBox(height: 24),
        Text('Recent activity', style: AppTextStyles.titleMedium),
        const SizedBox(height: 8),
        if (wallet.recent.isEmpty)
          const EmptyView(
            icon: Icons.account_balance_wallet_outlined,
            title: 'No wallet activity yet',
            message:
                'Trip pay and cash you collect show up here after each delivery.',
          )
        else
          MenuCard(
            children: [
              for (final e in wallet.recent) WalletEntryTile(entry: e),
            ],
          ),
      ],
    );
  }
}
