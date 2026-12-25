import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/cart/presentation/providers/cart_provider.dart';
import '../theme/app_colors.dart';
import 'route_paths.dart';
import '../theme/app_text_styles.dart';

/// Persistent bottom-navigation shell wrapping the four top-level tabs.
/// Each branch keeps its own navigation stack via [StatefulShellRoute].
///
/// Branch order (see app_router): 0 Home, 1 Orders, 2 Cart, 3 Profile. Cart is the raised
/// round button in the middle of the bar; Home, Orders and Account are regular tabs, and
/// Favourites pushes its page.
class MainShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  static const int _cartIndex = 2;

  void _go(int index) => navigationShell.goBranch(
    index,
    initialLocation: index == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartItemCount = ref.watch(cartProvider).itemCount;
    final current = navigationShell.currentIndex;

    return Scaffold(
      body: navigationShell,
      floatingActionButtonLocation: const _LowCenterDocked(),
      floatingActionButton: SizedBox(
        width: 66,
        height: 66,
        child: FloatingActionButton(
          heroTag: null,
          onPressed: () => _go(_cartIndex),
          shape: CircleBorder(
            side: BorderSide(color: AppColors.surface, width: 4),
          ),
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.surface,
          elevation: 6,
          child: Badge(
            isLabelVisible: cartItemCount > 0,
            label: Text('$cartItemCount'),
            backgroundColor: AppColors.secondary,
            textColor: AppColors.textPrimary,
            child: Icon(
              current == _cartIndex
                  ? Icons.shopping_cart
                  : Icons.shopping_cart_outlined,
              size: 28,
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: AppColors.surface,
        surfaceTintColor: AppColors.surface,
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        height: 68,
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            _NavItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: 'Home',
              selected: current == 0,
              onTap: () => _go(0),
            ),
            _NavItem(
              icon: Icons.receipt_long_outlined,
              selectedIcon: Icons.receipt_long,
              label: 'Orders',
              selected: current == 1,
              onTap: () => _go(1),
            ),
            const SizedBox(width: 76),
            // Favourites isn't a tab of its own; it opens the saved-restaurants page on top.
            _NavItem(
              icon: Icons.favorite_border_rounded,
              selectedIcon: Icons.favorite_rounded,
              label: 'Favourites',
              selected: false,
              onTap: () => context.push(RoutePaths.favorites),
            ),
            _NavItem(
              icon: Icons.person_outline_rounded,
              selectedIcon: Icons.person_rounded,
              label: 'Account',
              selected: current == 3,
              onTap: () => _go(3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centre-docked, but pushed [_drop] px down into the bar. Plain `centerDocked` puts the
/// button's centre on the bar's top edge, so half of it (~37 px) covered whatever scrolled
/// into the bottom middle of the page (e.g. the Rolls tile on Home). The notch follows the
/// button, so the bar still curves around it.
class _LowCenterDocked extends FloatingActionButtonLocation {
  const _LowCenterDocked();

  static const double _drop = 22;

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry scaffoldGeometry) {
    final docked = FloatingActionButtonLocation.centerDocked.getOffset(
      scaffoldGeometry,
    );
    return Offset(docked.dx, docked.dy + _drop);
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Expanded(
      child: InkResponse(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? selectedIcon : icon, color: color, size: 26),
            const SizedBox(height: 2),
            Text(
              label,
              style: AppTextStyles.caption.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 3,
              width: selected ? 28 : 0,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
