import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/available_orders_provider.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/new_order_alert_provider.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/new_order_trip.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/new_order_details.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/location_sharing_provider.dart';
import 'package:garuda_delivery/features/orders/presentation/screens/new_order_request_screen.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/new_order_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:garuda_delivery/core/constants/app_constants.dart';
import 'package:garuda_delivery/core/router/route_paths.dart';
import 'package:garuda_delivery/core/providers/order_sounds.dart';
import 'package:go_router/go_router.dart';

OrderModel _order(
  String id, {
  String restaurant = 'r-1',
  String status = 'ready_for_pickup',
  String pay = '40.00',
  String? km = '2.5',
  String method = 'cod',
  bool pin = true,
}) => OrderModel.fromJson({
  'id': id,
  'order_number': 'GRD-$id',
  'restaurant_id': restaurant,
  'restaurant_name': 'Shri Ganesh Bakery',
  'restaurant_address': 'Shop 6, Karaikal',
  'restaurant_latitude': pin ? '10.925000' : null,
  'restaurant_longitude': pin ? '79.838000' : null,
  'delivery_address_text': '19 Beach Rd, Karaikal',
  'status': status,
  'payment_method': method,
  'rider_pay': pay,
  'delivery_fee': '30.00',
  'total_amount': '223.00',
  'bill': km == null ? null : {'distance_km': km},
  'created_at': '2026-12-30T10:00:00Z',
});

void main() {
  test('the model reads the pickup point and the bill distance', () {
    final o = _order('1');
    expect(o.restaurantAddress, 'Shop 6, Karaikal');
    expect([o.restaurantLatitude, o.restaurantLongitude], [10.925, 79.838]);
    expect(o.dropDistanceKm, 2.5);
    expect(_order('2', km: null).dropDistanceKm, isNull);
  });

  test('trip: summed pay, longest drop, pickup distance and minutes', () {
    final trip = NewOrderTrip.of(
      [
        _order('1', pay: '40.00', km: '2.5'),
        _order('2', pay: '45.50', km: '4.1'),
      ],
      pilotLat: 10.925 + 0.0179, // just under 2 km north of the restaurant
      pilotLng: 79.838,
    );
    expect(trip.earnings, 85.5);
    expect(trip.dropKm, 4.1);
    expect(trip.pickupKm, closeTo(2.0, 0.05));
    expect(trip.minutesAway, 6); // 2 km at 20 km/h
    final noGps = NewOrderTrip.of([_order('1')]);
    expect([noGps.pickupKm, noGps.minutesAway], [null, null]);
    expect(formatKm(0.85), '850 m');
    expect(formatKm(4.123), '4.12 km');
  });

  test(
    'room: 2 when free, 1 more while the first waits at the restaurant, 0 after pickup',
    () {
      expect(roomForOrders([]), 2);
      expect(roomForOrders([_order('1', status: 'delivered')]), 2);
      expect(roomForOrders([_order('1')]), 1);
      expect(roomForOrders([_order('1'), _order('2')]), 0);
      expect(roomForOrders([_order('1', status: 'out_for_delivery')]), 0);
    },
  );

  test('a new-order alert groups unseen orders from the same restaurant', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final alerts = container.read(newOrderAlertProvider.notifier);
    final board = [
      _order('1'),
      _order('2', restaurant: 'r-2'),
      _order('3'),
      _order('4'),
    ];
    expect(alerts.takeNextGroup(board, room: 2).map((o) => o.id), ['1', '3']);
    alerts.closed('1');
    // 1 and 3 were shown; next comes 2 alone (its restaurant has nothing else new).
    expect(alerts.takeNextGroup(board, room: 2).map((o) => o.id), ['2']);
    alerts.closed('2');
    expect(alerts.takeNextGroup(board, room: 1).map((o) => o.id), ['4']);
  });

  testWidgets('two orders show each drop with its pay; the swipe accepts', (
    tester,
  ) async {
    var accepted = 0;
    final orders = [
      _order('1', pay: '40.00'),
      _order('2', pay: '45.50', method: 'online'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              const NewOrderTab(count: 2),
              NewOrderDetails(orders: orders, trip: NewOrderTrip.of(orders)),
              SwipeToAccept(
                label: 'Accept Orders',
                busy: false,
                onAccepted: () => accepted++,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.textContaining('(2 Orders)'), findsOneWidget);
    expect(find.text('Drops (2)'), findsOneWidget);
    expect(find.text('Paid online · no cash'), findsOneWidget);
    expect(find.textContaining('223.00 cash'), findsOneWidget);

    // A short drag snaps back; a full one accepts.
    final knob = find.byIcon(Icons.keyboard_double_arrow_right_rounded);
    await tester.drag(knob, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(accepted, 0);
    await tester.drag(knob, const Offset(800, 0));
    await tester.pumpAndSettle();
    expect(accepted, 1);
  });

  for (final size in const [Size(412, 915), Size(360, 640)]) {
    testWidgets(
      'the full request fits a ${size.width.toInt()}x${size.height.toInt()} phone',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // No pins: the map shows its plain panel, so no tiles are fetched in a test.
        final orders = [_order('1', pin: false), _order('2', pin: false)];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              availableOrdersProvider.overrideWith(_NoBoard.new),
              pilotPositionProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              home: NewOrderRequestScreen(orderId: '1', orders: orders),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Accept Orders'), findsOneWidget);
        expect(find.text('Deny'), findsOneWidget);
      },
    );
  }

  test(
    'a new job rings the Garuda tone for the 40 s a Pilot has to accept',
    () {
      expect(AppConstants.newOrderRingFor, const Duration(seconds: 40));
      expect(OrderSound.newOrder.file, 'new_job_ring.m4a');
      expect(OrderSound.newOrder.ringFor, const Duration(seconds: 40));
    },
  );

  testWidgets(
    'Deny declines every shown order on the server and goes Home even with nothing to pop',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      _declinedOnServer.clear();
      final orders = [_order('1', pin: false), _order('2', pin: false)];
      // Opened as the first page (e.g. from a link): there is nothing under it to pop.
      final router = GoRouter(
        initialLocation: '/request',
        routes: [
          GoRoute(
            path: RoutePaths.home,
            builder: (_, _) => const Scaffold(body: Text('Home page')),
          ),
          GoRoute(
            path: '/request',
            builder: (_, _) =>
                NewOrderRequestScreen(orderId: '1', orders: orders),
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          availableOrdersProvider.overrideWith(_NoBoard.new),
          pilotPositionProvider.overrideWith((ref) async => null),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Deny'));
      await tester.pumpAndSettle();

      expect(find.text('Home page'), findsOneWidget);
      expect(_declinedOnServer, ['1', '2']);
      expect(container.read(newOrderAlertProvider).declinedIds, {'1', '2'});
    },
  );

  testWidgets('not accepted in 40 s: the request closes itself as a deny', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final orders = [_order('1', pin: false)];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/request',
          builder: (_, _) =>
              NewOrderRequestScreen(orderId: '1', orders: orders),
        ),
      ],
    );
    final container = ProviderContainer(
      overrides: [
        availableOrdersProvider.overrideWith(_NoBoard.new),
        pilotPositionProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.push('/request');
    await tester.pumpAndSettle();
    expect(find.text('0:40'), findsOneWidget);

    await tester.pump(const Duration(seconds: 30));
    expect(find.text('0:10'), findsOneWidget);
    expect(container.read(newOrderAlertProvider).declinedIds, isEmpty);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(
      find.text('Time is up. The order went to other Pilots.'),
      findsOneWidget,
    );
    expect(container.read(newOrderAlertProvider).declinedIds, {'1'});
    expect(_declinedOnServer, contains('1'));
  });
}

/// Orders the screen sent to #127, across the tests that use [_NoBoard].
final _declinedOnServer = <String>[];

class _NoBoard extends AvailableOrdersNotifier {
  @override
  AvailableOrdersState build() => const AvailableOrdersState();

  @override
  Future<void> decline(String orderId) async => _declinedOnServer.add(orderId);
}
