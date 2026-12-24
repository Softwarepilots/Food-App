import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../providers/wallet_provider.dart';
import '../widgets/payout_entry_tile.dart';

/// Order earnings: the per-order ledger (#105), one row per delivered order, newest first,
/// with infinite scroll. These are earnings; the transfers are the weekly statements on
/// Wallet & Payouts.
class PayoutLedgerScreen extends ConsumerWidget {
  const PayoutLedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(payoutLedgerProvider);
    final notifier = ref.read(payoutLedgerProvider.notifier);

    // With rows already on screen, a failed refresh or next page is a SnackBar.
    ref.listen(payoutLedgerProvider.select((s) => s.failure), (_, failure) {
      if (failure != null && ref.read(payoutLedgerProvider).items.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
      }
    });

    final Widget body;
    if (state.items.isEmpty && state.isLoading) {
      body = const LoadingIndicator();
    } else if (state.items.isEmpty && state.failure != null) {
      body = ErrorView(failure: state.failure!, onRetry: notifier.refresh);
    } else if (state.items.isEmpty) {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: const EmptyView(
                title: 'No order earnings yet',
                message:
                    'Each delivered order adds a line here with its sales, commission and earning.',
                icon: Icons.receipt_long_outlined,
              ),
            ),
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
              notifier.loadMore();
            }
            return false;
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: state.items.length + (state.hasMore ? 1 : 0),
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (context, index) {
              if (index >= state.items.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: LoadingIndicator(size: 22),
                );
              }
              return PayoutEntryTile(entry: state.items[index]);
            },
          ),
        ),
      );
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Order earnings'),
      body: body,
    );
  }
}
