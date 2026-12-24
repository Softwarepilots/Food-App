import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../providers/payouts_provider.dart';
import '../widgets/statements_tab.dart';
import '../widgets/wallets_tab.dart';

/// "Payouts": partner wallets (#113/#114) and the weekly payout statements (#115–#118).
/// Garuda moves no money itself: the admin pays by UPI/bank and records it here.
class PayoutsScreen extends ConsumerStatefulWidget {
  const PayoutsScreen({super.key});

  @override
  ConsumerState<PayoutsScreen> createState() => _PayoutsScreenState();
}

class _PayoutsScreenState extends ConsumerState<PayoutsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _tabs.index == 0
      ? ref.read(walletBalancesProvider.notifier).refresh()
      : ref.read(payoutStatementsProvider.notifier).refresh();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Payouts',
                actions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: _refresh,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: const [
                  Tab(text: 'Wallets'),
                  Tab(text: 'Statements'),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                // Only the open tab is built (a TabBarView needs a fixed height inside this scroll
                // view); each tab's state lives in its provider, so switching back keeps it.
                child: _tabs.index == 0
                    ? const WalletsTab()
                    : const StatementsTab(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
