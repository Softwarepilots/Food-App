import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../checkout/presentation/providers/address_provider.dart';
import '../providers/delivery_location_provider.dart';

/// Home's location pill → "Deliver to": the phone's current location, any saved address,
/// or a new one. The pick sets where the restaurant list looks and Checkout's address.
Future<void> showDeliveryLocationSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _DeliveryLocationSheet(),
  );
}

class _DeliveryLocationSheet extends ConsumerWidget {
  const _DeliveryLocationSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(deliveryLocationProvider);
    final addresses = ref.watch(addressListProvider).addresses;
    final notifier = ref.read(deliveryLocationProvider.notifier);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          children: [
            Text('Deliver to', style: AppTextStyles.titleLarge),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.my_location, color: AppColors.primary),
              title: Text(
                'Use current location',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
              subtitle: location.failure != null && location.addressId == null
                  ? Text(
                      location.failure!.message,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.error,
                      ),
                    )
                  : (location.addressId == null && location.detail != null
                        ? Text(location.detail!, style: AppTextStyles.bodySmall)
                        : null),
              trailing: location.isLocating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: () {
                notifier.useCurrentLocation();
                Navigator.of(context).pop();
              },
            ),
            const Divider(color: AppColors.divider),
            if (addresses.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Saved addresses',
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              for (final address in addresses)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    address.label == 'work'
                        ? Icons.work_outline
                        : address.label == 'home'
                        ? Icons.home_outlined
                        : Icons.location_on_outlined,
                    color: AppColors.textPrimary,
                  ),
                  title: Text(
                    address.displayLabel,
                    style: AppTextStyles.titleMedium,
                  ),
                  subtitle: Text(
                    address.fullAddress,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall,
                  ),
                  trailing: location.addressId == address.id
                      ? const Icon(Icons.check_circle, color: AppColors.primary)
                      : null,
                  onTap: () {
                    notifier.useAddress(address);
                    Navigator.of(context).pop();
                  },
                ),
              const Divider(color: AppColors.divider),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add, color: AppColors.primary),
              title: Text(
                'Add new address',
                style: AppTextStyles.titleMedium.copyWith(
                  color: AppColors.primary,
                ),
              ),
              onTap: () {
                Navigator.of(context).pop();
                context.push(RoutePaths.addAddress);
              },
            ),
          ],
        ),
      ),
    );
  }
}
