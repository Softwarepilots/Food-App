import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../providers/menu_provider.dart';
import '../widgets/menu_item_row.dart';
import 'add_food_screen.dart';

/// Menu Management (#21 list, #23 availability, #85 photos, #22 via Add Dish, #126 via
/// the pencil on each row). The mock's
/// "Update Menu" button is "Add Dish" here: availability and photos already save on tap,
/// so there is nothing left for an "update" to send.
class MenuListScreen extends ConsumerStatefulWidget {
  const MenuListScreen({super.key});

  @override
  ConsumerState<MenuListScreen> createState() => _MenuListScreenState();
}

class _MenuListScreenState extends ConsumerState<MenuListScreen> {
  final _searchController = TextEditingController();
  bool _veg = true;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = ref.watch(myRestaurantProvider).value;
    if (restaurant == null) {
      return const Scaffold(
        appBar: PartnerAppBar(title: 'Menu Management'),
        body: EmptyView(
          title: 'Set up your restaurant first.',
          icon: Icons.storefront_outlined,
        ),
      );
    }

    final menuAsync = ref.watch(menuProvider(restaurant.id));
    final notifier = ref.read(menuProvider(restaurant.id).notifier);
    final foods = menuAsync.valueOrNull;

    final Widget body;
    if (foods != null) {
      final shown = filterMenu(foods, veg: _veg, query: _query);
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: shown.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 40),
                  EmptyView(
                    title: foods.isEmpty ? 'No dishes yet' : 'No dishes here',
                    message: foods.isEmpty
                        ? 'Tap Add Dish to add your first menu item.'
                        : (_query.isEmpty
                              ? 'No ${_veg ? 'veg' : 'non-veg'} dishes on your menu.'
                              : 'Nothing matches "$_query".'),
                    icon: Icons.restaurant_menu_outlined,
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: shown.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => MenuItemRow(
                  restaurantId: restaurant.id,
                  food: shown[index],
                ),
              ),
      );
    } else if (menuAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(menuAsync.error!),
        onRetry: notifier.refresh,
      );
    } else {
      body = const LoadingIndicator();
    }

    final vegCount = foods?.where((f) => f.isVeg).length;
    final nonVegCount = foods?.where((f) => !f.isVeg).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PartnerAppBar(title: 'Menu Management'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: _TypeTab(
                    label: vegCount == null ? 'Veg' : 'Veg ($vegCount)',
                    selected: _veg,
                    onTap: () => setState(() => _veg = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TypeTab(
                    label: nonVegCount == null
                        ? 'Non-Veg'
                        : 'Non-Veg ($nonVegCount)',
                    selected: !_veg,
                    onTap: () => setState(() => _veg = false),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search dishes',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _searchController.clear();
                          _query = '';
                        }),
                      ),
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: AppButton(
            label: 'Add Dish',
            icon: Icons.add_rounded,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    AddFoodScreen(restaurantId: restaurant.id, veg: _veg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mock's Veg / Non-Veg pill: solid maroon when selected, tinted otherwise.
class _TypeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TypeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.chipBackground,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTextStyles.labelLarge.copyWith(
              color: selected ? AppColors.surface : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
