import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

class RestaurantModel extends Equatable {
  final String id;
  final String name;
  final String coverImageUrl;
  final String addressLine;
  final String city;

  /// The map pin (#31). Null only from an older API that didn't send it.
  final double? latitude;
  final double? longitude;
  final double averageRating;
  final int totalReviews;
  final bool isActive;
  final bool isAcceptingOrders;
  final String approvalStatus;
  final String displayStatus;

  /// How far the restaurant delivers (#106), 1-30 km; null = no limit.
  final double? deliveryRadiusKm;

  /// The usual preparation time, used when an order is auto-accepted. Optional: #31 may
  /// not send `avg_prep_time_minutes`, and callers fall back to the DB default (30).
  final int? avgPrepTimeMinutes;

  /// Temporary Closure / Busy Mode end times (#133, migration 0019); null when not paused.
  final DateTime? closedUntil;
  final DateTime? busyUntil;

  const RestaurantModel({
    required this.id,
    required this.name,
    required this.coverImageUrl,
    required this.addressLine,
    required this.city,
    this.latitude,
    this.longitude,
    required this.averageRating,
    required this.totalReviews,
    required this.isActive,
    required this.isAcceptingOrders,
    required this.approvalStatus,
    required this.displayStatus,
    this.deliveryRadiusKm,
    this.avgPrepTimeMinutes,
    this.closedUntil,
    this.busyUntil,
  });

  factory RestaurantModel.fromJson(Map<String, dynamic> json) => RestaurantModel(
        id: json['id'] as String,
        name: json['name'] as String,
        coverImageUrl: json['cover_image_url'] as String? ?? '',
        addressLine: json['address_line'] as String? ?? '',
        city: json['city'] as String? ?? '',
        latitude: json['latitude'] == null ? null : _parseDecimal(json['latitude']),
        longitude: json['longitude'] == null ? null : _parseDecimal(json['longitude']),
        averageRating: _parseDecimal(json['average_rating']),
        totalReviews: json['total_reviews'] as int? ?? 0,
        isActive: json['is_active'] as bool? ?? true,
        isAcceptingOrders: json['is_accepting_orders'] as bool? ?? true,
        approvalStatus: json['approval_status'] as String? ?? 'pending',
        displayStatus: json['display_status'] as String? ?? 'pending',
        deliveryRadiusKm: json['delivery_radius_km'] == null ? null : _parseDecimal(json['delivery_radius_km']),
        avgPrepTimeMinutes: (json['avg_prep_time_minutes'] as num?)?.toInt(),
        closedUntil: DateTime.tryParse(json['closed_until'] as String? ?? '')?.toLocal(),
        busyUntil: DateTime.tryParse(json['busy_until'] as String? ?? '')?.toLocal(),
      );

  bool get isApproved => approvalStatus == 'approved';

  @override
  List<Object?> get props => [
        id,
        name,
        coverImageUrl,
        addressLine,
        city,
        latitude,
        longitude,
        averageRating,
        totalReviews,
        isActive,
        isAcceptingOrders,
        approvalStatus,
        displayStatus,
        deliveryRadiusKm,
        avgPrepTimeMinutes,
        closedUntil,
        busyUntil,
      ];
}
