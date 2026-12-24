import 'package:equatable/equatable.dart';

/// One row of #94 GET /notifications/. `notificationType` is the server's string:
/// for a restaurant owner 'order_received', 'order_cancelled', 'rider_picked_up',
/// 'order_delivered', 'restaurant_approved', 'restaurant_rejected', 'document_approved',
/// 'document_rejected' or 'welcome' (others may be added later, so the UI must have a
/// default for unknown types).
class NotificationModel extends Equatable {
  final String id;
  final String title;
  final String body;
  final String notificationType;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.notificationType,
    required this.data,
    required this.readAt,
    required this.createdAt,
  });

  bool get isRead => readAt != null;

  /// The order this notification is about, when there is one.
  String? get orderId => data['order_id'] as String?;

  factory NotificationModel.fromJson(Map<String, dynamic> json) => NotificationModel(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        notificationType: json['notification_type'] as String? ?? '',
        data: (json['data'] as Map<String, dynamic>?) ?? const {},
        readAt: json['read_at'] == null ? null : DateTime.parse(json['read_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  NotificationModel markedRead() => NotificationModel(
        id: id,
        title: title,
        body: body,
        notificationType: notificationType,
        data: data,
        readAt: readAt ?? DateTime.now(),
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [id, title, body, notificationType, data, readAt, createdAt];
}
