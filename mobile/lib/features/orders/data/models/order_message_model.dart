import 'package:equatable/equatable.dart';

/// One chat message between the customer and the delivery partner (#75 / #76).
/// [isMine] comes from the server, so bubbles are placed without knowing the user id.
class OrderMessageModel extends Equatable {
  final String id;

  /// `'customer'` or `'delivery_partner'` (the backend `user_role` strings).
  final String senderRole;
  final String body;
  final DateTime createdAt;
  final bool isMine;

  const OrderMessageModel({
    required this.id,
    required this.senderRole,
    required this.body,
    required this.createdAt,
    required this.isMine,
  });

  factory OrderMessageModel.fromJson(Map<String, dynamic> json) {
    return OrderMessageModel(
      id: json['id'] as String,
      senderRole: json['sender_role'] as String,
      body: json['body'] as String,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isMine: json['is_mine'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [id, senderRole, body, createdAt, isMine];
}

/// #75 `OrderChat`: the thread of one order. [canSend] is true only while a rider is
/// assigned and the order isn't delivered or cancelled; afterwards it's read-only.
class OrderChatModel extends Equatable {
  final String orderId;
  final String status;
  final bool canSend;
  final List<OrderMessageModel> messages;

  const OrderChatModel({
    required this.orderId,
    required this.status,
    required this.canSend,
    required this.messages,
  });

  factory OrderChatModel.fromJson(Map<String, dynamic> json) {
    return OrderChatModel(
      orderId: json['order_id'] as String,
      status: json['status'] as String,
      canSend: json['can_send'] as bool? ?? false,
      messages: (json['messages'] as List<dynamic>? ?? const [])
          .map((m) => OrderMessageModel.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [orderId, status, canSend, messages];
}
