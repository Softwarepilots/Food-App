import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// Partial restaurant model for the admin dashboard's restaurant table — it
/// intentionally ignores nested fields (images, business_hours, cuisine_tags,
/// etc.) the table doesn't render; those are safely dropped by `fromJson`.
class RestaurantAdminModel extends Equatable {
  final String id;
  final String name;
  final String city;
  final String approvalStatus;
  final String rejectionReason;
  final bool isActive;
  final bool isAcceptingOrders;
  final double commissionRatePercent;

  /// Flat ₹ added to every order from this restaurant (taxed with the food, kept by the restaurant).
  final double packingCharge;

  const RestaurantAdminModel({
    required this.id,
    required this.name,
    required this.city,
    required this.approvalStatus,
    required this.rejectionReason,
    required this.isActive,
    required this.isAcceptingOrders,
    required this.commissionRatePercent,
    this.packingCharge = 0,
  });

  factory RestaurantAdminModel.fromJson(Map<String, dynamic> json) => RestaurantAdminModel(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        city: json['city'] as String? ?? '',
        approvalStatus: json['approval_status'] as String? ?? 'pending',
        rejectionReason: json['rejection_reason'] as String? ?? '',
        isActive: json['is_active'] as bool? ?? true,
        isAcceptingOrders: json['is_accepting_orders'] as bool? ?? true,
        commissionRatePercent: _parseDecimal(json['commission_rate_percent'], fallback: 15),
        packingCharge: _parseDecimal(json['packing_charge']),
      );

  bool get isPending => approvalStatus == 'pending';

  @override
  List<Object?> get props =>
      [id, name, city, approvalStatus, rejectionReason, isActive, isAcceptingOrders, commissionRatePercent, packingCharge];
}
