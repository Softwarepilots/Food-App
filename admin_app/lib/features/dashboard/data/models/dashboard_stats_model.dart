import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

int _parseInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? fallback;
}

class UserStats extends Equatable {
  final int customer;
  final int restaurantOwner;
  final int deliveryPartner;
  final int admin;
  final int total;

  const UserStats({
    required this.customer,
    required this.restaurantOwner,
    required this.deliveryPartner,
    required this.admin,
    required this.total,
  });

  factory UserStats.fromJson(Map<String, dynamic> json) => UserStats(
        customer: _parseInt(json['customer']),
        restaurantOwner: _parseInt(json['restaurant_owner']),
        deliveryPartner: _parseInt(json['delivery_partner']),
        admin: _parseInt(json['admin']),
        total: _parseInt(json['total']),
      );

  @override
  List<Object?> get props => [customer, restaurantOwner, deliveryPartner, admin, total];
}

class RestaurantStats extends Equatable {
  final int pending;
  final int approved;
  final int rejected;
  final int total;

  const RestaurantStats({required this.pending, required this.approved, required this.rejected, required this.total});

  factory RestaurantStats.fromJson(Map<String, dynamic> json) => RestaurantStats(
        pending: _parseInt(json['pending']),
        approved: _parseInt(json['approved']),
        rejected: _parseInt(json['rejected']),
        total: _parseInt(json['total']),
      );

  @override
  List<Object?> get props => [pending, approved, rejected, total];
}

class OrderStats extends Equatable {
  final int active;
  final int todayCount;
  final double todayRevenue;
  final int total;

  const OrderStats({required this.active, required this.todayCount, required this.todayRevenue, required this.total});

  factory OrderStats.fromJson(Map<String, dynamic> json) => OrderStats(
        active: _parseInt(json['active']),
        todayCount: _parseInt(json['today_count']),
        todayRevenue: _parseDecimal(json['today_revenue']),
        total: _parseInt(json['total']),
      );

  @override
  List<Object?> get props => [active, todayCount, todayRevenue, total];
}

class DeliveryStats extends Equatable {
  final int online;
  final int unverified;
  final int total;

  const DeliveryStats({required this.online, required this.unverified, required this.total});

  factory DeliveryStats.fromJson(Map<String, dynamic> json) => DeliveryStats(
        online: _parseInt(json['online']),
        unverified: _parseInt(json['unverified']),
        total: _parseInt(json['total']),
      );

  @override
  List<Object?> get props => [online, unverified, total];
}

class RevenueStats extends Equatable {
  final double totalDelivered;
  final double totalCommission;

  const RevenueStats({required this.totalDelivered, required this.totalCommission});

  factory RevenueStats.fromJson(Map<String, dynamic> json) => RevenueStats(
        totalDelivered: _parseDecimal(json['total_delivered']),
        totalCommission: _parseDecimal(json['total_commission']),
      );

  @override
  List<Object?> get props => [totalDelivered, totalCommission];
}

/// A1 Dashboard "Top Performing Partners" table row.
class TopRestaurantModel extends Equatable {
  final String id;
  final String name;
  final String ownerPhone;
  final List<String> cuisineTags;
  final String city;
  final double averageRating;
  final double commissionRatePercent;
  final int completedOrders;
  final bool isActive;

  const TopRestaurantModel({
    required this.id,
    required this.name,
    required this.ownerPhone,
    required this.cuisineTags,
    required this.city,
    required this.averageRating,
    required this.commissionRatePercent,
    required this.completedOrders,
    required this.isActive,
  });

  factory TopRestaurantModel.fromJson(Map<String, dynamic> json) => TopRestaurantModel(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        ownerPhone: json['owner_phone'] as String? ?? '',
        cuisineTags: (json['cuisine_tags'] as List<dynamic>?)?.cast<String>() ?? const [],
        city: json['city'] as String? ?? '',
        averageRating: _parseDecimal(json['average_rating']),
        commissionRatePercent: _parseDecimal(json['commission_rate_percent']),
        completedOrders: _parseInt(json['completed_orders']),
        isActive: json['is_active'] as bool? ?? true,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        ownerPhone,
        cuisineTags,
        city,
        averageRating,
        commissionRatePercent,
        completedOrders,
        isActive,
      ];
}

class DashboardStatsModel extends Equatable {
  final UserStats users;
  final RestaurantStats restaurants;
  final OrderStats orders;
  final DeliveryStats delivery;
  final RevenueStats revenue;
  final List<TopRestaurantModel> topRestaurants;

  const DashboardStatsModel({
    required this.users,
    required this.restaurants,
    required this.orders,
    required this.delivery,
    required this.revenue,
    required this.topRestaurants,
  });

  factory DashboardStatsModel.fromJson(Map<String, dynamic> json) => DashboardStatsModel(
        users: UserStats.fromJson(json['users'] as Map<String, dynamic>? ?? const {}),
        restaurants: RestaurantStats.fromJson(json['restaurants'] as Map<String, dynamic>? ?? const {}),
        orders: OrderStats.fromJson(json['orders'] as Map<String, dynamic>? ?? const {}),
        delivery: DeliveryStats.fromJson(json['delivery'] as Map<String, dynamic>? ?? const {}),
        revenue: RevenueStats.fromJson(json['revenue'] as Map<String, dynamic>? ?? const {}),
        topRestaurants: (json['top_restaurants'] as List<dynamic>?)
                ?.map((e) => TopRestaurantModel.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );

  @override
  List<Object?> get props => [users, restaurants, orders, delivery, revenue, topRestaurants];
}
