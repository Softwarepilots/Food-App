import 'package:equatable/equatable.dart';

DateTime _parseDate(dynamic value) {
  if (value == null) return DateTime.now();
  return DateTime.tryParse(value.toString()) ?? DateTime.now();
}

class ReviewModel extends Equatable {
  final String id;
  final String customerName;
  final String restaurantName;
  final String orderNumber;
  final int? deliveryRating;
  final String comment;
  final DateTime createdAt;

  const ReviewModel({
    required this.id,
    required this.customerName,
    required this.restaurantName,
    required this.orderNumber,
    this.deliveryRating,
    required this.comment,
    required this.createdAt,
  });

  factory ReviewModel.fromJson(Map<String, dynamic> json) => ReviewModel(
        id: json['id'] as String,
        customerName: json['customer_name'] as String? ?? 'Garuda user',
        restaurantName: json['restaurant_name'] as String? ?? '',
        orderNumber: json['order_number'] as String? ?? '',
        deliveryRating: json['delivery_rating'] as int?,
        comment: json['comment'] as String? ?? '',
        createdAt: _parseDate(json['created_at']),
      );

  @override
  List<Object?> get props => [id, customerName, restaurantName, orderNumber, deliveryRating, comment, createdAt];
}
