import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/logo_badge.dart';

/// Desktop-web dashboard chrome: a persistent dark left sidebar, grouped by
/// area, rather than restaurant_app's bottom `NavigationBar` — this app is
/// viewed in a wide browser window, not a phone.
class MainShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            selectedIndex: navigationShell.currentIndex,
            onSelect: (index) => navigationShell.goBranch(index, initialLocation: index == navigationShell.currentIndex),
            onLogout: () => ref.read(authProvider.notifier).logout(),
          ),
          Expanded(child: navigationShell),
        ],
      ),
    );
  }
}

class _NavEntry {
  final int branchIndex;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavEntry(this.branchIndex, this.icon, this.selectedIcon, this.label);
}

class _Sidebar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;

  const _Sidebar({required this.selectedIndex, required this.onSelect, required this.onLogout});

  // Branch indices match the StatefulShellRoute order in app_router.dart exactly;
  // display order/grouping here is purely visual.
  static const _sections = <(String, List<_NavEntry>)>[
    ('MAIN', [_NavEntry(0, Icons.dashboard_outlined, Icons.dashboard, 'Dashboard')]),
    (
      'MANAGEMENT',
      [
        _NavEntry(4, Icons.receipt_long_outlined, Icons.receipt_long, 'Orders'),
        _NavEntry(1, Icons.storefront_outlined, Icons.storefront, 'Restaurants'),
        _NavEntry(11, Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'Payouts'),
        _NavEntry(8, Icons.restaurant_menu_outlined, Icons.restaurant_menu, 'Food Menus'),
      ],
    ),
    (
      'USERS & FLEET',
      [
        _NavEntry(3, Icons.two_wheeler_outlined, Icons.two_wheeler, 'Delivery Partners'),
        _NavEntry(2, Icons.people_outline, Icons.people, 'Customers'),
        _NavEntry(7, Icons.event_available_outlined, Icons.event_available, 'Gigs'),
      ],
    ),
    (
      'MARKETING & CONFIG',
      [
        _NavEntry(5, Icons.local_offer_outlined, Icons.local_offer, 'Coupons & Offers'),
        _NavEntry(6, Icons.view_carousel_outlined, Icons.view_carousel, 'Banners'),
        _NavEntry(9, Icons.category_outlined, Icons.category, 'Home Categories'),
        _NavEntry(10, Icons.request_quote_outlined, Icons.request_quote, 'Billing & Rates'),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      color: AppColors.sidebarBackground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Row(
              children: [
                const LogoBadge(width: 44, height: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Garuda Admin',
                    style: AppTextStyles.titleMedium.copyWith(color: AppColors.sidebarText, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final (label, entries) in _sections) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                    child: Text(
                      label,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.sidebarSectionLabel,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  for (final entry in entries)
                    _SidebarItem(
                      entry: entry,
                      selected: entry.branchIndex == selectedIndex,
                      onTap: () => onSelect(entry.branchIndex),
                    ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.sidebarDivider),
          Padding(
            padding: const EdgeInsets.all(12),
            child: _SidebarItem(
              entry: const _NavEntry(-1, Icons.logout_outlined, Icons.logout, 'Log out'),
              selected: false,
              onTap: onLogout,
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final _NavEntry entry;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarItem({required this.entry, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.sidebarActive : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  selected ? entry.selectedIcon : entry.icon,
                  size: 20,
                  color: selected ? Colors.white : AppColors.sidebarTextMuted,
                ),
                const SizedBox(width: 12),
                Text(
                  entry.label,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: selected ? Colors.white : AppColors.sidebarText,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
