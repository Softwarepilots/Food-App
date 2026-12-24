import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/restaurant_admin_model.dart';
import '../providers/restaurant_admin_provider.dart';
import '../widgets/approval_badge.dart';
import '../widgets/reject_reason_dialog.dart';
import '../widgets/restaurant_categories_dialog.dart';
import '../widgets/restaurant_documents_dialog.dart';

class RestaurantsScreen extends ConsumerStatefulWidget {
  const RestaurantsScreen({super.key});

  @override
  ConsumerState<RestaurantsScreen> createState() => _RestaurantsScreenState();
}

class _RestaurantsScreenState extends ConsumerState<RestaurantsScreen> {
  String? _actingOnId;

  Future<void> _approve(RestaurantAdminModel restaurant) async {
    setState(() => _actingOnId = restaurant.id);
    try {
      await ref.read(restaurantAdminListProvider.notifier).approve(restaurant.id);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  Future<void> _reject(RestaurantAdminModel restaurant) async {
    final reason = await showRejectReasonDialog(
      context,
      title: 'Reject restaurant',
      hint: 'Why is this restaurant being rejected?',
    );
    if (reason == null || !mounted) return;

    setState(() => _actingOnId = restaurant.id);
    try {
      await ref.read(restaurantAdminListProvider.notifier).reject(restaurant.id, reason);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  Future<void> _editCommission(RestaurantAdminModel restaurant) async {
    final rateController = TextEditingController(text: restaurant.commissionRatePercent.toStringAsFixed(2));
    final packingController = TextEditingController(text: restaurant.packingCharge.toStringAsFixed(2));
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Commission & packing'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: rateController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Commission %', suffixText: '%'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: packingController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Packing charge (₹)',
                  prefixText: '₹ ',
                  helperText: 'Optional. Added to every order, with food GST.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop((rateController.text.trim(), packingController.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null) return;
    final (rateText, packingText) = result;
    if (rateText.isEmpty) return;
    final rate = double.tryParse(rateText);
    if (rate == null || rate < 0 || rate > 100) {
      _showError('Commission must be a number between 0 and 100.');
      return;
    }
    // Blank packing leaves the current charge as it is (#63 only changes fields it's sent).
    final packing = packingText.isEmpty ? null : double.tryParse(packingText);
    if (packingText.isNotEmpty && (packing == null || packing < 0 || packing > 500)) {
      _showError('Packing charge must be between ₹0 and ₹500.');
      return;
    }

    setState(() => _actingOnId = restaurant.id);
    try {
      await ref
          .read(restaurantAdminListProvider.notifier)
          .setCommission(restaurant.id, rate, packingCharge: packing);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  Future<void> _editCategories(RestaurantAdminModel restaurant) async {
    final saved = await showRestaurantCategoriesDialog(context, restaurantId: restaurant.id, name: restaurant.name);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Categories saved.')));
    }
  }

  void _showError(Object e) {
    if (!mounted) return;
    final message = e is String ? e : Failure.fromException(e).message;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(restaurantAdminListProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(restaurantAdminListProvider.notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Restaurants',
                actions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => ref.read(restaurantAdminListProvider.notifier).refresh(),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 5))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Status:', style: AppTextStyles.bodyMedium),
                        const SizedBox(width: 12),
                        DropdownButton<RestaurantApprovalFilter>(
                          value: state.filter,
                          items: [
                            for (final filter in RestaurantApprovalFilter.values)
                              DropdownMenuItem(value: filter, child: Text(filter.label)),
                          ],
                          onChanged: (filter) {
                            if (filter != null) ref.read(restaurantAdminListProvider.notifier).setFilter(filter);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildBody(state),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(RestaurantAdminListState state) {
    if (state.isLoading && state.restaurants.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.restaurants.isEmpty) {
      return ErrorView(failure: state.failure!, onRetry: () => ref.read(restaurantAdminListProvider.notifier).refresh());
    }
    if (state.restaurants.isEmpty) {
      return const EmptyView(
        title: 'No restaurants',
        message: 'No restaurants match this filter.',
        icon: Icons.storefront_outlined,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Name')),
          DataColumn(label: Text('City')),
          DataColumn(label: Text('Approval')),
          DataColumn(label: Text('Active')),
          DataColumn(label: Text('Accepting orders')),
          DataColumn(label: Text('Commission %')),
          DataColumn(label: Text('Documents')),
          DataColumn(label: Text('Menu')),
          DataColumn(label: Text('Actions')),
        ],
        rows: [
          for (final restaurant in state.restaurants)
            DataRow(cells: [
              DataCell(Text(restaurant.name)),
              DataCell(Text(restaurant.city)),
              DataCell(ApprovalBadge(status: restaurant.approvalStatus)),
              DataCell(Icon(
                restaurant.isActive ? Icons.check_circle : Icons.cancel,
                color: restaurant.isActive ? AppColors.success : AppColors.error,
                size: 18,
              )),
              DataCell(Icon(
                restaurant.isAcceptingOrders ? Icons.check_circle : Icons.cancel,
                color: restaurant.isAcceptingOrders ? AppColors.success : AppColors.error,
                size: 18,
              )),
              DataCell(
                TextButton(
                  onPressed: _actingOnId == restaurant.id ? null : () => _editCommission(restaurant),
                  child: Text(
                    restaurant.packingCharge > 0
                        ? '${restaurant.commissionRatePercent.toStringAsFixed(2)}% · '
                              '${Formatters.currency(restaurant.packingCharge)} packing'
                        : '${restaurant.commissionRatePercent.toStringAsFixed(2)}%',
                  ),
                ),
              ),
              DataCell(
                TextButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => RestaurantDocumentsDialog(restaurant: restaurant),
                  ),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  label: const Text('View'),
                ),
              ),
              DataCell(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      onPressed: () => context.go(RoutePaths.foodMenu(restaurant.id)),
                      icon: const Icon(Icons.restaurant_menu, size: 18),
                      label: const Text('Menu'),
                    ),
                    IconButton(
                      tooltip: 'Home categories',
                      icon: const Icon(Icons.category_outlined, size: 18),
                      onPressed: () => _editCategories(restaurant),
                    ),
                  ],
                ),
              ),
              DataCell(
                restaurant.isPending
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _actingOnId == restaurant.id ? null : () => _approve(restaurant),
                            child: const Text('Approve'),
                          ),
                          TextButton(
                            onPressed: _actingOnId == restaurant.id ? null : () => _reject(restaurant),
                            style: TextButton.styleFrom(foregroundColor: AppColors.error),
                            child: const Text('Reject'),
                          ),
                        ],
                      )
                    : const Text('—'),
              ),
            ]),
        ],
      ),
    );
  }
}
