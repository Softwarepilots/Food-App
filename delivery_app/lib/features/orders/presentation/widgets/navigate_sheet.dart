import '../../../profile/data/models/partner_profile_model.dart';
import '../../data/models/order_model.dart';
import '../../data/models/tracking_model.dart';

/// Where the Navigate button sends the Pilot: the restaurant before pickup, the customer
/// after ([currentLeg]).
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

/// The leg of the trip the Pilot is on, the only one the map and Navigate show: the
/// restaurant until the food is picked up (#125), then the customer. The drop stays hidden
/// before pickup so the Pilot heads to the restaurant first. Unknown status (the order isn't
/// loaded yet) counts as the pickup leg.
NavigateTarget currentLeg(OrderStatus? status) => switch (status) {
  OrderStatus.outForDelivery ||
  OrderStatus.delivered => NavigateTarget.customer,
  _ => NavigateTarget.restaurant,
};

/// The map point for [leg] from #71, or null when that place has no pin.
MapPointModel? legPoint(OrderTrackingModel t, NavigateTarget leg) =>
    leg == NavigateTarget.restaurant ? t.restaurant : t.delivery;
