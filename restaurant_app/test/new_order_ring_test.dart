import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/constants/app_constants.dart';
import 'package:garuda_partner/core/network/api_response.dart';
import 'package:garuda_partner/core/providers/order_sounds.dart';
import 'package:garuda_partner/core/push/push_notifications.dart';
import 'package:garuda_partner/features/orders/data/datasources/order_remote_datasource.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';
import 'package:garuda_partner/features/orders/presentation/providers/order_list_provider.dart';

/// Records what would play instead of playing it.
class _Sounds extends OrderSounds {
  final played = <(String, OrderSound)>[];
  final stopped = <String>[];

  @override
  Future<void> play(
    String orderId,
    OrderSound sound, {
    bool ring = true,
    bool live = false,
  }) async => played.add((orderId, sound));

  @override
  Future<void> stop([String? orderId]) async => stopped.add(orderId ?? '');
}

/// #29 returns whatever [orders] holds at the time of the poll.
class _Orders extends OrderRemoteDataSource {
  _Orders() : super(Dio());

  List<OrderModel> orders = const [];

  @override
  Future<PaginatedResult<OrderModel>> getRestaurantOrders({
    int page = 1,
    String? status,
  }) async => PaginatedResult.single(orders);
}

OrderModel _order(String id, OrderStatus status) => OrderModel(
  id: id,
  orderNumber: 'GD$id',
  items: const [
    OrderItemModel(foodName: 'Masala Dosa', quantity: 1, lineTotal: 120),
  ],
  customerName: 'Ramesh Kumar',
  customerPhone: '',
  deliveryAddressText: 'No.12 Gandhi Nagar, Karaikal',
  status: status,
  paymentStatus: 'pending',
  paymentMethod: 'cod',
  totalAmount: 320,
  createdAt: DateTime(2026, 12, 31, 9, 20),
);

void main() {
  test('the new-order ring is the Garuda tone for up to 3 minutes', () {
    expect(OrderSound.newOrder.file, 'new_order_ring.m4a');
    expect(OrderSound.newOrder.ringFor, const Duration(minutes: 3));
    expect(AppConstants.newOrderRingFor, const Duration(minutes: 3));
    // Background pushes ring on their own channel with the 3-minute file.
    final ring = PushChannels.all.where((c) => c.id == 'garuda_order_ring');
    expect(ring.single.sound?.sound, 'garuda_order_ring');
  });

  test('rings for a new order and stops once it is no longer waiting', () async {
    final sounds = _Sounds();
    final api = _Orders();
    final container = ProviderContainer(
      overrides: [
        orderSoundsProvider.overrideWithValue(sounds),
        orderRemoteDataSourceProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    final list = container.read(orderListProvider.notifier);
    await list.refresh(); // the first poll never rings

    api.orders = [_order('1', OrderStatus.placed)];
    await list.refresh();
    expect(sounds.played, [('1', OrderSound.newOrder)]);
    expect(sounds.stopped, isEmpty);

    // Still waiting on the next poll: keeps ringing.
    await list.refresh();
    expect(sounds.stopped, isEmpty);

    // Accepted on another phone (or by the customer cancelling): the ring stops.
    api.orders = [_order('1', OrderStatus.accepted)];
    await list.refresh();
    expect(sounds.stopped, ['1']);
  });
}
