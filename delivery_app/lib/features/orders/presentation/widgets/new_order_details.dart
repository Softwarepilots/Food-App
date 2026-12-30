import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import '../providers/new_order_trip.dart';

/// The body of New Order Request's card: estimated earnings, Pickup / Drop distances, where to
/// pick up and, for two orders from one restaurant, each drop with its pay and distance.
class NewOrderDetails extends StatelessWidget {
  final List<OrderModel> orders;
  final NewOrderTrip trip;

  const NewOrderDetails({super.key, required this.orders, required this.trip});

  @override
  Widget build(BuildContext context) {
    final first = orders.first;
    final distances = [
      if (trip.pickupKm != null) 'Pickup: ${formatKm(trip.pickupKm!)}',
      if (trip.dropKm != null) 'Drop: ${formatKm(trip.dropKm!)}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Estimated Earnings',
          textAlign: TextAlign.center,
          style: AppTextStyles.titleLarge.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        Text(
          Formatters.currency(trip.earnings),
          textAlign: TextAlign.center,
          style: AppTextStyles.displayLarge.copyWith(color: AppColors.primary),
        ),
        if (distances.isNotEmpty)
          Text(
            distances.join('   |   '),
            textAlign: TextAlign.center,
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Divider(height: 1, thickness: 1.5, color: AppColors.secondary),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: _Chip(label: 'Pick up'),
        ),
        const SizedBox(height: 10),
        _Line(
          icon: Icons.storefront_rounded,
          text: first.restaurantName,
          style: AppTextStyles.headlineSmall.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        if (first.restaurantAddress.isNotEmpty)
          _Line(icon: Icons.location_on_rounded, text: first.restaurantAddress),
        if (trip.minutesAway != null)
          _Line(
            icon: Icons.schedule_rounded,
            text:
                '${trip.minutesAway} min${trip.minutesAway == 1 ? '' : 's'} away',
          ),
        const SizedBox(height: 12),
        if (orders.length == 1)
          _Drop(order: first, showPay: false)
        else ...[
          _Chip(label: 'Drops (${orders.length})'),
          const SizedBox(height: 10),
          for (var i = 0; i < orders.length; i++) ...[
            _Drop(order: orders[i], number: i + 1),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

/// A small maroon label like "Pick up".
class _Chip extends StatelessWidget {
  final String label;

  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface),
      ),
    );
  }
}

/// A maroon icon and dark text, 16 pt unless [style] says otherwise.
class _Line extends StatelessWidget {
  final IconData icon;
  final String text;
  final TextStyle? style;

  const _Line({required this.icon, required this.text, this.style});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style:
                  style ??
                  AppTextStyles.bodyLarge.copyWith(
                    color: AppColors.textPrimary,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One drop: the customer's address, cash to collect or "Paid online", and (for a
/// multi-order) its number, trip pay and distance.
class _Drop extends StatelessWidget {
  final OrderModel order;
  final int? number;
  final bool showPay;

  const _Drop({required this.order, this.number, this.showPay = true});

  @override
  Widget build(BuildContext context) {
    final isCod = order.paymentMethod == 'cod';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (number != null) ...[
            CircleAvatar(
              radius: 15,
              backgroundColor: AppColors.primary,
              child: Text(
                '$number',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.surface,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ] else ...[
            const Icon(Icons.home_rounded, color: AppColors.primary, size: 26),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DROP',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  order.deliveryAddressText.isEmpty
                      ? 'Customer address'
                      : order.deliveryAddressText,
                  style: AppTextStyles.bodyLarge.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isCod
                      ? 'Collect ${Formatters.currency(order.totalAmount)} cash'
                      : 'Paid online · no cash',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: isCod ? AppColors.warning : AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          if (showPay) ...[
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formatters.currency(order.tripPay),
                  style: AppTextStyles.titleLarge.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                if (order.dropDistanceKm != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      formatKm(order.dropDistanceKm!),
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
