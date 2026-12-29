import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/order_model.dart';
import 'order_status_badge.dart';

/// The Pilot coming for a packed order, like Zomato's "<name> has arrived" row (migration
/// 0015): who it is, whether they're at the counter, a call button, and the 4-digit pickup
/// code. The owner tells the Pilot the code with the food; the Pilot types it to pick up, so
/// the order only leaves with the Pilot who was handed it.
class RiderPickupCard extends StatelessWidget {
  final OrderModel order;

  const RiderPickupCard({super.key, required this.order});

  Future<void> _call(BuildContext context, String phone) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Call ${order.riderLabel} on $phone')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final arrived = order.riderArrivedAt != null;
    final phone = order.riderPhone;
    final code = order.pickupCode;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: arrived
          ? orderCardDecoration().copyWith(
              border: Border.all(color: AppColors.success, width: 1.5),
            )
          : orderCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: arrived
                    ? AppColors.success.withValues(alpha: 0.12)
                    : AppColors.chipBackground,
                child: Icon(
                  Icons.two_wheeler_rounded,
                  color: arrived ? AppColors.success : AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      arrived
                          ? '${order.riderLabel} has arrived'
                          : '${order.riderLabel} is on the way',
                      style: AppTextStyles.titleMedium,
                    ),
                    Text(
                      arrived
                          ? 'Hand over the food with the pickup code'
                          : 'Coming to pick up this order',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              if (phone != null && phone.isNotEmpty)
                IconButton.filledTonal(
                  tooltip: 'Call ${order.riderLabel}',
                  onPressed: () => _call(context, phone),
                  icon: const Icon(
                    Icons.call_rounded,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          if (code != null) ...[
            const Divider(height: 22, color: AppColors.divider),
            Row(
              children: [
                Expanded(
                  child: Text('Pickup code', style: AppTextStyles.bodyMedium),
                ),
                for (final digit in code.split(''))
                  Container(
                    width: 38,
                    height: 44,
                    margin: const EdgeInsets.only(left: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      digit,
                      style: AppTextStyles.headlineSmall.copyWith(
                        color: AppColors.surface,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One line for the Orders list: "<name> has arrived · Code 1234".
class RiderPickupLine extends StatelessWidget {
  final OrderModel order;

  const RiderPickupLine({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final arrived = order.riderArrivedAt != null;
    final color = arrived ? AppColors.success : AppColors.primary;
    final who = arrived
        ? '${order.riderLabel} has arrived'
        : '${order.riderLabel} is on the way';
    return Row(
      children: [
        Icon(Icons.two_wheeler_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            order.pickupCode == null ? who : '$who · Code ${order.pickupCode}',
            style: AppTextStyles.caption.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
