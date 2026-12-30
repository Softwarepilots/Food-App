import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import '../../../../core/constants/app_constants.dart';
import '../../data/models/order_model.dart';

/// What New Order Request shows above the swipe: the total trip pay, how far the restaurant
/// is from the Pilot, the longest drop and the riding minutes to the restaurant. Pure, so it
/// is tested without a phone.
class NewOrderTrip extends Equatable {
  final double earnings;

  /// Pilot → restaurant, straight line, km. Null without a GPS fix or restaurant pin.
  final double? pickupKm;

  /// Restaurant → customer from the bill; the longest one for a multi-order.
  final double? dropKm;

  /// Riding minutes to the restaurant at [AppConstants.pilotRideSpeedKmh], at least 1.
  final int? minutesAway;

  const NewOrderTrip({
    required this.earnings,
    this.pickupKm,
    this.dropKm,
    this.minutesAway,
  });

  factory NewOrderTrip.of(
    List<OrderModel> orders, {
    double? pilotLat,
    double? pilotLng,
  }) {
    final earnings = orders.fold<double>(0, (sum, o) => sum + o.tripPay);
    final drops = orders.map((o) => o.dropDistanceKm).whereType<double>();
    final dropKm = drops.isEmpty ? null : drops.reduce(math.max);
    final first = orders.isEmpty ? null : orders.first;
    double? pickupKm;
    if (first != null &&
        pilotLat != null &&
        pilotLng != null &&
        first.restaurantLatitude != null &&
        first.restaurantLongitude != null) {
      pickupKm = kmBetween(
        pilotLat,
        pilotLng,
        first.restaurantLatitude!,
        first.restaurantLongitude!,
      );
    }
    final minutes = pickupKm == null
        ? null
        : math.max(1, (pickupKm / AppConstants.pilotRideSpeedKmh * 60).ceil());
    return NewOrderTrip(
      earnings: earnings,
      pickupKm: pickupKm,
      dropKm: dropKm,
      minutesAway: minutes,
    );
  }

  @override
  List<Object?> get props => [earnings, pickupKm, dropKm, minutesAway];
}

/// Great-circle distance in km (haversine).
double kmBetween(double lat1, double lng1, double lat2, double lng2) {
  const earthKm = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1), dLng = rad(lng2 - lng1);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * earthKm * math.asin(math.sqrt(h.toDouble()));
}

/// "4.12 km" / "850 m", for the Pickup / Drop line and the per-order chips.
String formatKm(double km) => km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(km < 10 ? 2 : 1)} km';
