import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../data/datasources/analytics_remote_datasource.dart';
import '../providers/analytics_provider.dart';
import '../widgets/analytics_cards.dart';
import '../widgets/analytics_range_tabs.dart';

/// Analytics (#102): delivered orders and payout for 7 days / 30 days / 3 months, against
/// the window just before. The server computes every number; this screen only shows them.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  AnalyticsRange _range = AnalyticsRange.week;

  Future<void> _refresh() async {
    try {
      final _ = await ref.refresh(analyticsProvider(_range).future);
    } catch (_) {
      // Shown by the listener below (SnackBar) or the ErrorView.
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = analyticsProvider(_range);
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
      final analytics = async.value!;
      content = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          OrdersChartCard(analytics: analytics, range: _range),
          const SizedBox(height: 16),
          AnalyticsEarningsCard(analytics: analytics),
        ],
      );
    } else if (async.hasError) {
      content = ErrorView(
        failure: Failure.fromException(async.error!),
        onRetry: () => ref.invalidate(provider),
      );
    } else {
      content = const LoadingIndicator();
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Analytics'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: AnalyticsRangeTabs(
              selected: _range,
              onChanged: (r) => setState(() => _range = r),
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
