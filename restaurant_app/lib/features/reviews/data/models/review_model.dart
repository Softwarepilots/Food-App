import 'package:equatable/equatable.dart';

DateTime _parseDate(dynamic value) {
  if (value == null) return DateTime.now();
  return DateTime.tryParse(value.toString()) ?? DateTime.now();
}

class ReviewModel extends Equatable {
  final String id;
  final String customerName;
  final String orderNumber;
  final int rating;
  final String comment;
  final String restaurantReply;
  final String? deliveryPartnerName;
  final int? deliveryRating;
  final DateTime createdAt;

  const ReviewModel({
    required this.id,
    required this.customerName,
    required this.orderNumber,
    required this.rating,
    required this.comment,
    required this.restaurantReply,
    this.deliveryPartnerName,
    this.deliveryRating,
    required this.createdAt,
  });

  factory ReviewModel.fromJson(Map<String, dynamic> json) => ReviewModel(
        id: json['id'] as String,
        customerName: json['customer_name'] as String? ?? 'Garuda user',
        orderNumber: json['order_number'] as String? ?? '',
        rating: json['rating'] as int? ?? 0,
        comment: json['comment'] as String? ?? '',
        restaurantReply: json['restaurant_reply'] as String? ?? '',
        deliveryPartnerName: json['delivery_partner_name'] as String?,
        deliveryRating: json['delivery_rating'] as int?,
        createdAt: _parseDate(json['created_at']),
      );

  ReviewModel copyWith({String? restaurantReply}) => ReviewModel(
        id: id,
        customerName: customerName,
        orderNumber: orderNumber,
        rating: rating,
        comment: comment,
        restaurantReply: restaurantReply ?? this.restaurantReply,
        deliveryPartnerName: deliveryPartnerName,
        deliveryRating: deliveryRating,
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [
        id,
        customerName,
        orderNumber,
        rating,
        comment,
        restaurantReply,
        deliveryPartnerName,
        deliveryRating,
        createdAt,
      ];
}
