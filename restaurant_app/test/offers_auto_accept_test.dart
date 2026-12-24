import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/core/network/api_response.dart';
import 'package:garuda_partner/features/dashboard/data/models/dashboard_model.dart';
import 'package:garuda_partner/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:garuda_partner/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:garuda_partner/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_partner/features/earnings/presentation/providers/earnings_provider.dart';
import 'package:garuda_partner/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:garuda_partner/features/offers/data/datasources/offer_remote_datasource.dart';
import 'package:garuda_partner/features/offers/data/models/coupon_model.dart';
import 'package:garuda_partner/features/offers/presentation/providers/create_offer_provider.dart';
import 'package:garuda_partner/features/offers/presentation/providers/offers_provider.dart';
import 'package:garuda_partner/features/offers/presentation/screens/create_offer_screen.dart';
import 'package:garuda_partner/features/offers/presentation/screens/offers_screen.dart';
import 'package:garuda_partner/features/orders/data/datasources/order_remote_datasource.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';
import 'package:garuda_partner/features/orders/presentation/providers/new_order_alert_provider.dart';
import 'package:garuda_partner/features/orders/presentation/providers/order_list_provider.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/settings/data/datasources/partner_settings_local_datasource.dart';
import 'package:garuda_partner/features/settings/presentation/providers/partner_settings_provider.dart';

const _restaurant = RestaurantModel(
  id: 'r-1',
  name: 'Hotel Sri Murugan',
  coverImageUrl: '',
  addressLine: 'No.12 Gandhi Nagar',
  city: 'Karaikal',
  averageRating: 4.5,
  totalReviews: 120,
  isActive: true,
  isAcceptingOrders: true,
  approvalStatus: 'approved',
  displayStatus: 'open',
  avgPrepTimeMinutes: 25,
);

class _MyRestaurant extends MyRestaurantNotifier {
  @override
  Future<RestaurantModel?> build() async => _restaurant;
}

CouponModel _coupon(String id, {bool active = true}) => CouponModel(
  id: id,
  code: 'CODE$id',
  discountType: DiscountType.percentage,
  discountValue: 20,
  minOrderValue: 299,
  isActive: active,
);

class _FakeOffers extends OfferRemoteDataSource {
  _FakeOffers() : super(Dio());

  List<CouponModel> coupons = [_coupon('1'), _coupon('2', active: false)];
  AppException? failWith;
  CouponDraft? created;

  @override
  Future<List<CouponModel>> getCoupons(String restaurantId) async => coupons;

  @override
  Future<CouponModel> createCoupon(
    String restaurantId,
    CouponDraft draft,
  ) async {
    if (failWith != null) throw failWith!;
    created = draft;
    return _coupon('new');
  }

  @override
  Future<CouponModel> setActive(
    String restaurantId,
    String couponId, {
    required bool isActive,
  }) async {
    if (failWith != null) throw failWith!;
    return _coupon(couponId, active: isActive);
  }
}

class _FakeSettings extends PartnerSettingsLocalDataSource {
  _FakeSettings({required this.autoAccept});

  final bool autoAccept;

  @override
  Future<bool> get newOrderSound async => true;

  @override
  Future<bool> get autoAcceptOrders async => autoAccept;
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
  createdAt: DateTime(2026, 12, 23, 9, 20),
);

/// Records #30 calls instead of hitting the API.
class _FakeOrders extends OrderRemoteDataSource {
  _FakeOrders() : super(Dio());

  final calls = <(String, OrderStatus, int?)>[];

  @override
  Future<PaginatedResult<OrderModel>> getRestaurantOrders({
    int page = 1,
    String? status,
  }) async => PaginatedResult.single(const []);

  @override
  Future<OrderModel> updateStatus(
    String orderId,
    OrderStatus status, {
    int? prepTimeMinutes,
  }) async {
    calls.add((orderId, status, prepTimeMinutes));
    return _order(orderId, status);
  }
}

/// The order list without its poll timer; [emit] stands in for a poll.
class _Orders extends OrderListNotifier {
  @override
  OrderListState build() => const OrderListState();

  @override
  Future<void> refresh() async {}

  void emit(List<OrderModel> orders) => state = OrderListState(orders: orders);
}

class _Dashboard extends DashboardNotifier {
  @override
  Future<DashboardModel?> build() async => const DashboardModel(
    restaurantName: 'Hotel Sri Murugan',
    displayStatus: 'open',
    todayOrdersCount: 15,
    pendingOrdersCount: 2,
    completedOrdersCount: 12,
    cancellationRatePercent: 0,
    rating: 4.5,
  );
}

class _Unread extends UnreadCountNotifier {
  @override
  int build() => 0;
}

void main() {
  group('OffersNotifier', () {
    test('loads #99 and reverts a switch the server refuses', () async {
      final fake = _FakeOffers();
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          offerRemoteDataSourceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(offersProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(offersProvider.notifier).load();
      expect(container.read(offersProvider).coupons.length, 2);
      expect(container.read(offersProvider).hasLoaded, isTrue);

      await container.read(offersProvider.notifier).setActive('2', true);
      expect(container.read(offersProvider).coupons[1].isActive, isTrue);

      fake.failWith = const ServerException('Nope', code: 'not_found');
      await expectLater(
        container.read(offersProvider.notifier).setActive('1', false),
        throwsA(isA<ServerException>()),
      );
      final state = container.read(offersProvider);
      expect(state.coupons[0].isActive, isTrue, reason: 'reverted');
      expect(state.updatingIds, isEmpty);
    });
  });

  group('CreateOfferNotifier', () {
    test('keeps #100 field errors for the form', () async {
      final fake = _FakeOffers()
        ..failWith = const ValidationException(
          'Please check the highlighted fields.',
          fieldErrors: {
            'code': ['This code is already taken.'],
          },
        );
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          offerRemoteDataSourceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(createOfferProvider, (_, _) {});
      addTearDown(sub.close);

      const draft = CouponDraft(
        code: 'FLAT30',
        discountType: DiscountType.flat,
        discountValue: 30,
      );
      expect(
        await container.read(createOfferProvider.notifier).submit(draft),
        isFalse,
      );
      final failure = container.read(createOfferProvider).failure;
      expect(
        OfferFormRules.serverError(failure, 'code'),
        'This code is already taken.',
      );

      fake.failWith = null;
      expect(
        await container.read(createOfferProvider.notifier).submit(draft),
        isTrue,
      );
      expect(fake.created, draft);
      expect(container.read(createOfferProvider).failure, isNull);
    });
  });

  group('Auto accept', () {
    ProviderContainer containerFor(_FakeOrders orders, {required bool on}) {
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          orderRemoteDataSourceProvider.overrideWithValue(orders),
          partnerSettingsLocalDataSourceProvider.overrideWithValue(
            _FakeSettings(autoAccept: on),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('on: accepts with the restaurant prep time', () async {
      final orders = _FakeOrders();
      final container = containerFor(orders, on: true);
      await container.read(myRestaurantProvider.future);

      final done = await container
          .read(newOrderAlertProvider.notifier)
          .autoAcceptIfEnabled(_order('9', OrderStatus.placed));
      expect(done, isTrue);
      expect(orders.calls, [('9', OrderStatus.accepted, 25)]);
    });

    test('off: leaves the order for the request sheet', () async {
      final orders = _FakeOrders();
      final container = containerFor(orders, on: false);

      final done = await container
          .read(newOrderAlertProvider.notifier)
          .autoAcceptIfEnabled(_order('9', OrderStatus.placed));
      expect(done, isFalse);
      expect(orders.calls, isEmpty);
    });

    testWidgets(
      'Home auto-accepts a new order instead of popping the request',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);

        final orders = _FakeOrders();
        final container = ProviderContainer(
          overrides: [
            myRestaurantProvider.overrideWith(_MyRestaurant.new),
            dashboardProvider.overrideWith(_Dashboard.new),
            unreadNotificationsCountProvider.overrideWith(_Unread.new),
            orderListProvider.overrideWith(_Orders.new),
            orderRemoteDataSourceProvider.overrideWithValue(orders),
            partnerSettingsLocalDataSourceProvider.overrideWithValue(
              _FakeSettings(autoAccept: true),
            ),
            earningsProvider.overrideWith(
              (ref, period) => Stream.value(const EarningsModel(
                period: 'today',
                total: 0,
                sales: 0,
                commission: 0,
                completedOrders: 0,
                previousTotal: 0,
                changePercent: null,
                daily: [],
              )),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        // The quick-action grid from the mock sits on Home.
        for (final label in [
          'Manage Orders',
          'Update Menu',
          'Create Offers',
          'View Analytics',
          'Discount Coupons',
          'Support',
        ]) {
          expect(find.text(label), findsOneWidget);
        }

        final list = container.read(orderListProvider.notifier) as _Orders;
        list.emit([]); // first poll: nothing waiting
        await tester.pumpAndSettle();
        list.emit([_order('3', OrderStatus.placed)]);
        await tester.pumpAndSettle();

        expect(find.text('New Order!'), findsNothing);
        expect(find.text('Order #GD3 auto-accepted'), findsOneWidget);
        expect(orders.calls, [('3', OrderStatus.accepted, 25)]);
      },
    );
  });

  group('Offer screens', () {
    testWidgets('Discount Coupons lists offers with switches', (tester) async {
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          offerRemoteDataSourceProvider.overrideWithValue(_FakeOffers()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: OffersScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Coupons'), findsOneWidget);
      expect(find.text('20% OFF'), findsNWidgets(2));
      expect(find.text('CODE1'), findsOneWidget);
      expect(find.byKey(const Key('offer-active-2')), findsOneWidget);
      expect(find.text('Create Offer'), findsOneWidget); // FAB
    });

    testWidgets('Discount Coupons empty state', (tester) async {
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          offerRemoteDataSourceProvider.overrideWithValue(
            _FakeOffers()..coupons = [],
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: OffersScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No offers yet'), findsOneWidget);
    });

    testWidgets('Create Offer validates, then shows the server field error', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final fake = _FakeOffers()
        ..failWith = const ValidationException(
          'Please check the highlighted fields.',
          fieldErrors: {
            'code': ['This code is already taken.'],
          },
        );
      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          offerRemoteDataSourceProvider.overrideWithValue(fake),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CreateOfferScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Offer'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a discount above 0'), findsOneWidget);
      expect(find.text('Enter a coupon code'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('offer-value')), '30');
      await tester.enterText(find.byKey(const Key('offer-code')), 'flat30');
      await tester.pump();
      expect(find.text('Flat 30% OFF'), findsOneWidget); // live preview

      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Offer'));
      await tester.pumpAndSettle();
      expect(find.text('This code is already taken.'), findsOneWidget);
    });
  });
}
