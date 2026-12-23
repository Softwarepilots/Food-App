import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/menu/data/models/food_model.dart';
import 'package:garuda_partner/features/menu/presentation/providers/menu_provider.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';
import 'package:garuda_partner/features/orders/presentation/providers/new_order_alert_provider.dart';
import 'package:garuda_partner/features/orders/presentation/providers/order_list_provider.dart';
import 'package:garuda_partner/features/orders/presentation/screens/order_details_screen.dart';

OrderModel _order(String id, OrderStatus status, {double? subtotal}) =>
    OrderModel(
      id: id,
      orderNumber: 'GD$id',
      items: const [
        OrderItemModel(
          foodName: 'Masala Dosa',
          quantity: 2,
          unitPrice: 60,
          lineTotal: 120,
        ),
      ],
      customerName: 'Ramesh Kumar',
      customerPhone: '+919876543210',
      deliveryAddressText: 'No.12 Gandhi Nagar, Karaikal',
      status: status,
      paymentStatus: 'pending',
      paymentMethod: 'cod',
      subtotal: subtotal,
      taxAmount: subtotal == null ? null : 6,
      deliveryFee: subtotal == null ? null : 30,
      discountAmount: subtotal == null ? null : 0,
      totalAmount: 156,
      createdAt: DateTime(2026, 12, 23, 9, 20),
    );

FoodModel _food(String name, String type) => FoodModel(
  id: name,
  name: name,
  imageUrl: '',
  basePrice: 50,
  foodType: type,
  isAvailable: true,
  isBestseller: false,
  averageRating: 0,
  totalReviews: 0,
);

/// A fixed order list: no API, no polling timer.
class _FixedOrders extends OrderListNotifier {
  _FixedOrders(this.orders);

  final List<OrderModel> orders;

  @override
  OrderListState build() => OrderListState(orders: orders);

  @override
  Future<void> refresh() async {}
}

void main() {
  group('NewOrderAlertNotifier', () {
    test(
      'the first poll only records waiting orders; later new ones pop once',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final alerts = container.read(newOrderAlertProvider.notifier);

        final waiting = _order('1', OrderStatus.placed);
        expect(
          alerts.takeNext([waiting]),
          isNull,
          reason: 'already there at app start',
        );

        final fresh = _order('2', OrderStatus.placed);
        expect(alerts.takeNext([fresh, waiting])?.id, '2');
        expect(container.read(newOrderAlertProvider).showingId, '2');

        // While one is on screen nothing else pops, and after closing it never comes back.
        final another = _order('3', OrderStatus.placed);
        expect(alerts.takeNext([another, fresh, waiting]), isNull);
        alerts.closed('2');
        expect(alerts.takeNext([another, fresh, waiting])?.id, '3');
        alerts.closed('3');
        expect(alerts.takeNext([another, fresh, waiting]), isNull);
      },
    );

    test('only placed orders pop', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final alerts = container.read(newOrderAlertProvider.notifier);
      alerts.takeNext(const []);

      expect(alerts.takeNext([_order('4', OrderStatus.preparing)]), isNull);
      expect(alerts.takeNext([_order('5', OrderStatus.cancelled)]), isNull);
    });
  });

  group('OrderHistoryFilter', () {
    final orders = [
      for (final status in OrderStatus.values) _order(status.apiValue, status),
    ];

    test('each chip keeps the right statuses', () {
      expect(
        OrderHistoryFilter.all.apply(orders),
        hasLength(OrderStatus.values.length),
      );
      expect(OrderHistoryFilter.newOrders.apply(orders).map((o) => o.status), [
        OrderStatus.placed,
      ]);
      expect(OrderHistoryFilter.preparing.apply(orders).map((o) => o.status), [
        OrderStatus.accepted,
        OrderStatus.preparing,
        OrderStatus.readyForPickup,
      ]);
      expect(OrderHistoryFilter.delivered.apply(orders).map((o) => o.status), [
        OrderStatus.delivered,
      ]);
    });

    test('Home tile counts come from the same rules', () {
      final counts = ActiveOrderCounts.from(orders);
      expect(
        counts,
        const ActiveOrderCounts(waiting: 1, preparing: 3, outForDelivery: 1),
      );
    });
  });

  test('filterMenu splits veg / non-veg and searches by name', () {
    final foods = [
      _food('Masala Dosa', 'veg'),
      _food('Vegan Bowl', 'vegan'),
      _food('Egg Curry', 'egg'),
      _food('Chicken Biryani', 'non_veg'),
    ];
    expect(filterMenu(foods, veg: true).map((f) => f.name), [
      'Masala Dosa',
      'Vegan Bowl',
    ]);
    expect(filterMenu(foods, veg: false).map((f) => f.name), [
      'Egg Curry',
      'Chicken Biryani',
    ]);
    expect(filterMenu(foods, veg: false, query: ' BIRY ').map((f) => f.name), [
      'Chicken Biryani',
    ]);
    expect(filterMenu(foods, veg: true, query: 'biryani'), isEmpty);
  });

  test('OrderModel reads the bill lines and unit price the API sends', () {
    final order = OrderModel.fromJson({
      'id': 'o-1',
      'order_number': 'GD1',
      'items': [
        {
          'food_name': 'Idly',
          'quantity': 2,
          'unit_price': '30.00',
          'line_total': '60.00',
        },
      ],
      'status': 'placed',
      'subtotal': '60.00',
      'delivery_fee': '30.00',
      'tax_amount': '3.00',
      'discount_amount': '0.00',
      'total_amount': '93.00',
      'created_at': '2026-12-23T09:20:00Z',
    });
    expect(order.subtotal, 60);
    expect(order.deliveryFee, 30);
    expect(order.taxAmount, 3);
    expect(order.discountAmount, 0);
    expect(order.items.single.unitPrice, 30);
  });

  group('OrderDetailsScreen', () {
    Future<void> pump(
      WidgetTester tester,
      OrderModel pushed,
      List<OrderModel> polled,
    ) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            orderListProvider.overrideWith(() => _FixedOrders(polled)),
          ],
          child: MaterialApp(home: OrderDetailsScreen(order: pushed)),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the server bill and the next step for the polled copy', (
      tester,
    ) async {
      final pushed = _order('9', OrderStatus.placed, subtotal: 120);
      final polled = _order('9', OrderStatus.accepted, subtotal: 120);
      await pump(tester, pushed, [polled]);

      expect(find.text('Ramesh Kumar'), findsOneWidget);
      expect(find.text('Masala Dosa'), findsOneWidget);
      expect(find.text('x2'), findsOneWidget);
      expect(find.text('Taxes'), findsOneWidget);
      expect(find.text('Delivery fee'), findsOneWidget);
      expect(
        find.text('Discount'),
        findsNothing,
        reason: 'a zero discount is hidden',
      );
      // The polled copy (accepted) wins over the pushed one (placed).
      expect(find.text('Start preparing'), findsOneWidget);
      expect(find.text('Reject order'), findsOneWidget);
    });

    testWidgets('falls back to the pushed order and hides bill rows it lacks', (
      tester,
    ) async {
      await pump(tester, _order('7', OrderStatus.readyForPickup), const []);

      expect(find.text('Taxes'), findsNothing);
      expect(find.text('Total Amount'), findsOneWidget);
      expect(find.textContaining('Waiting for a Garuda Pilot'), findsOneWidget);
    });
  });
}
