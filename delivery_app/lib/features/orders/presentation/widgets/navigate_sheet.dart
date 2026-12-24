import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../profile/data/models/partner_profile_model.dart';
import '../../data/models/tracking_model.dart';

/// Where the Navigate button can send the Pilot. #41 moves an order straight to
/// out_for_delivery, so the trip still starts with the restaurant pickup.
enum NavigateTarget { restaurant, customer }

/// Google Maps directions to [p] (the Google Maps app if installed, else the browser);
/// OpenStreetMap has no turn-by-turn. The start is the phone's own location.
///
/// Travel mode follows the Pilot's vehicle: two-wheeler routing (bikes and scooters, which
/// Google offers in India) and cycling routes for bicycles; cars, or an unknown vehicle,
/// get driving directions.
Uri directionsUri(MapPointModel p, VehicleType? vehicle) {
  final mode = switch (vehicle) {
    VehicleType.motorcycle || VehicleType.scooter => 'two-wheeler',
    VehicleType.bicycle => 'bicycling',
    VehicleType.car || null => 'driving',
  };
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '${p.latitude},${p.longitude}',
    'travelmode': mode,
  });
}

/// Asks "Navigate to the restaurant or the customer?". Returns null if dismissed.
/// A target without a map pin is shown disabled.
Future<NavigateTarget?> showNavigateSheet(
  BuildContext context, {
  required bool hasRestaurant,
  required bool hasCustomer,
}) {
  return showModalBottomSheet<NavigateTarget>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Navigate to', style: AppTextStyles.titleMedium),
            ),
            ListTile(
              enabled: hasRestaurant,
              leading: const Icon(
                Icons.storefront_rounded,
                color: AppColors.primary,
              ),
              title: const Text('Restaurant (pickup)'),
              subtitle: hasRestaurant
                  ? null
                  : const Text('No map pin for this restaurant'),
              onTap: () => Navigator.pop(context, NavigateTarget.restaurant),
            ),
            ListTile(
              enabled: hasCustomer,
              leading: const Icon(Icons.home_rounded, color: AppColors.primary),
              title: const Text('Customer (drop)'),
              subtitle: hasCustomer
                  ? null
                  : const Text('No map pin for this address'),
              onTap: () => Navigator.pop(context, NavigateTarget.customer),
            ),
          ],
        ),
      ),
    ),
  );
}
