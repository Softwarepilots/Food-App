import 'package:equatable/equatable.dart';

double? _parseCoordinate(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

/// One pin on the map. Coordinates arrive as decimal strings (numeric(9,6) in the DB).
class MapPointModel extends Equatable {
  final double latitude;
  final double longitude;

  const MapPointModel({required this.latitude, required this.longitude});

  /// Null when either coordinate is missing, so the map simply leaves that pin out.
  static MapPointModel? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final lat = _parseCoordinate(json['latitude']);
    final lng = _parseCoordinate(json['longitude']);
    if (lat == null || lng == null) return null;
    return MapPointModel(latitude: lat, longitude: lng);
  }

  @override
  List<Object?> get props => [latitude, longitude];
}

/// #71 `OrderTracking` for the C14 live map. [rider] is set only while the order is out for delivery and the
/// rider has shared a point; [delivery] is null for addresses saved without coordinates.
class OrderTrackingModel extends Equatable {
  final String orderId;
  final String status;
  final MapPointModel? restaurant;
  final MapPointModel? delivery;
  final MapPointModel? rider;
  final DateTime? riderRecordedAt;

  const OrderTrackingModel({
    required this.orderId,
    required this.status,
    this.restaurant,
    this.delivery,
    this.rider,
    this.riderRecordedAt,
  });

  factory OrderTrackingModel.fromJson(Map<String, dynamic> json) {
    final rider = json['rider'] as Map<String, dynamic>?;
    return OrderTrackingModel(
      orderId: json['order_id'] as String,
      status: json['status'] as String,
      restaurant: MapPointModel.fromJson(json['restaurant'] as Map<String, dynamic>?),
      delivery: MapPointModel.fromJson(json['delivery'] as Map<String, dynamic>?),
      rider: MapPointModel.fromJson(rider),
      riderRecordedAt: rider == null ? null : DateTime.tryParse(rider['recorded_at'] as String? ?? '')?.toLocal(),
    );
  }

  @override
  List<Object?> get props => [orderId, status, restaurant, delivery, rider, riderRecordedAt];
}
