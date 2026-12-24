import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/datasources/earnings_remote_datasource.dart';
import '../../data/models/earnings_model.dart';
import '../providers/earnings_provider.dart';
import '../widgets/earnings_period_tabs.dart';
import '../widgets/earnings_summary_card.dart';
import '../widgets/earnings_trend_chart.dart';

/// Earnings tab (#93). A Pilot earns each delivered order's trip pay; the server
/// computes every number, this screen only shows them.
class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  EarningsPeriod _period = EarningsPeriod.today;

  Future<void> _refresh() async {
    try {
      final _ = await ref.refresh(earningsProvider(_period).future);
    } catch (_) {
      // Shown by the listener below (SnackBar) or the ErrorView.
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = earningsProvider(_period);
    final async = ref.watch(provider);

    // A failed pull-to-refresh keeps the old numbers on screen and says why.
    ref.listen(provider, (_, next) {
      if (next.hasError && next.hasValue && !next.isLoading) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(Failure.fromException(next.error!).message)),
          );
      }
    });

    final Widget content;
    if (async.hasValue) {
      content = _EarningsBody(earnings: async.value!);
    } else if (async.hasError) {
      content = ErrorView(
        failure: Failure.fromException(async.error!),
        onRetry: () => ref.invalidate(provider),
      );
    } else {
      content = const LoadingIndicator();
    }

    return Scaffold(
      appBar: const PilotAppBar(title: 'Earnings'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: EarningsPeriodTabs(
              selected: _period,
              onChanged: (p) => setState(() => _period = p),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: async.hasValue
                  ? content
                  // Scrollable even without data, so pull-to-refresh still works.
                  : LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: constraints.maxHeight,
                          child: content,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningsBody extends StatelessWidget {
  final EarningsModel earnings;

  const _EarningsBody({required this.earnings});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        EarningsSummaryCard(earnings: earnings),
        const SizedBox(height: 16),
        AppButton(
          label: 'View Details',
          onPressed: () => context.push(RoutePaths.deliveries),
        ),
        const SizedBox(height: 12),
        AppButton(
          key: const Key('earnings-wallet'),
          label: 'Wallet & Payouts',
          icon: Icons.account_balance_wallet_outlined,
          variant: AppButtonVariant.outlined,
          onPressed: () => context.push(RoutePaths.wallet),
        ),
        const SizedBox(height: 16),
        EarningsTrendChart(daily: earnings.daily),
      ],
    );
  }
}
