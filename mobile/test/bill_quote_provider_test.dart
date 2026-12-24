import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/cart/data/models/cart_item_model.dart';
import 'package:foodapp_customer/features/cart/presentation/providers/cart_provider.dart';
import 'package:foodapp_customer/features/checkout/data/models/address_model.dart';
import 'package:foodapp_customer/features/checkout/domain/repositories/address_repository.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/address_provider.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/bill_quote_provider.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:foodapp_customer/features/menu/data/models/food_model.dart';
import 'package:foodapp_customer/features/orders/data/models/bill_model.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';
import 'package:foodapp_customer/features/orders/domain/repositories/order_repository.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_repository_provider.dart';

import 'order_quote_remote_datasource_test.dart' show billJson;

CartItemModel _dosa(int quantity) => CartItemModel(
  restaurantId: 'r-1',
  restaurantName: 'Spice Garden',
  food: FoodModel.fromJson({
    'id': 'f-1',
    'name': 'Masala Dosa',
    'base_price': '120.00',
  }),
  quantity: quantity,
);

BillModel _bill(String payable) =>
    BillModel.fromJson({...billJson, 'payable': payable});

class _FakeAddresses implements AddressRepository {
  @override
  Future<List<AddressModel>> getAddresses() async => const [
    AddressModel(
      id: 'ad-1',
      label: 'home',
      addressLine1: '12 Beach Rd',
      city: 'Karaikal',
      state: 'Puducherry',
      pincode: '609602',
      latitude: 10.92,
      longitude: 79.83,
      isDefault: true,
    ),
  ];

  @override
  List<AddressModel>? cachedAddresses() => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// #107 answers from [quotes] in order (a Completer lets a test hold one open);
/// #24 records expected_payable and fails with [placeError].
class _FakeOrders implements OrderRepository {
  final List<Map<String, Object?>> quoteCalls = [];
  final List<FutureOr<BillModel> Function()> quotes = [];
  final List<String?> expectedPayables = [];
  AppException placeError = const ServerException(
    'The price has changed. Please check the new bill.',
    statusCode: 409,
    code: 'price_changed',
  );

  @override
  Future<BillModel> quoteOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    String? couponCode,
  }) async {
    quoteCalls.add({
      'restaurant_id': restaurantId,
      'address_id': addressId,
      'quantity': items.single['quantity'],
      'coupon_code': couponCode,
    });
    return quotes.removeAt(0)();
  }

  @override
  Future<OrderModel> createOrder({
    required String restaurantId,
    required String addressId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    String? notes,
    String? idempotencyKey,
    String? couponCode,
    String? expectedPayable,
  }) async {
    expectedPayables.add(expectedPayable);
    throw placeError;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// Past the debounce, so the queued quote has run.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  late _FakeOrders orders;
  late ProviderContainer container;

  setUp(() {
    orders = _FakeOrders();
    container = ProviderContainer(
      overrides: [
        addressRepositoryProvider.overrideWithValue(_FakeAddresses()),
        orderRepositoryProvider.overrideWithValue(orders),
      ],
    );
    container.read(cartProvider.notifier).addItem(_dosa(2));
    // The screen keeps the auto-disposed quote alive; so does this listener.
    container.listen(billQuoteProvider, (_, _) {});
  });

  tearDown(() => container.dispose());

  test('quotes the cart against the selected address once it loads', () async {
    orders.quotes.add(() => _bill('330.00'));
    await _settle();

    expect(orders.quoteCalls, [
      {
        'restaurant_id': 'r-1',
        'address_id': 'ad-1',
        'quantity': 2,
        'coupon_code': null,
      },
    ]);
    final state = container.read(billQuoteProvider);
    expect(state.bill!.payable, 330);
    expect(state.isLoading, isFalse);
    expect(state.canPlaceOrder, isTrue);
  });

  test(
    'cart changes are debounced into one quote, keeping the last bill meanwhile',
    () async {
      orders.quotes.add(() => _bill('330.00'));
      await _settle();

      final next = Completer<BillModel>();
      orders.quotes.add(() => next.future);
      final cart = container.read(cartProvider.notifier);
      cart.addItem(_dosa(1));
      cart.addItem(_dosa(1));

      var state = container.read(billQuoteProvider);
      expect(state.isLoading, isTrue);
      expect(state.bill!.payable, 330); // still on screen
      expect(state.canPlaceOrder, isFalse);

      await _settle();
      expect(orders.quoteCalls, hasLength(2)); // one quote for both taps
      expect(orders.quoteCalls.last['quantity'], 4);
      expect(container.read(billQuoteProvider).bill!.payable, 330);

      next.complete(_bill('590.00'));
      await Future<void>.delayed(Duration.zero);
      state = container.read(billQuoteProvider);
      expect(state.bill!.payable, 590);
      expect(state.isLoading, isFalse);
    },
  );

  test(
    "a refused cart shows the server's reason and can't be placed",
    () async {
      orders.quotes.add(
        () => throw const ValidationException(
          'Please check the highlighted fields.',
          fieldErrors: {
            'items': ['Minimum order is ₹149. Add ₹29 more.'],
          },
        ),
      );
      await _settle();

      final state = container.read(billQuoteProvider);
      expect(state.bill, isNull);
      expect(state.errorMessage, 'Minimum order is ₹149. Add ₹29 more.');
      expect(state.isRefusal, isTrue);
      expect(state.canPlaceOrder, isFalse);
    },
  );

  test('a lost connection keeps the last bill and offers a retry', () async {
    orders.quotes
      ..add(() => _bill('330.00'))
      ..add(() => throw const NetworkException());
    await _settle();
    await container.read(billQuoteProvider.notifier).refresh();

    final state = container.read(billQuoteProvider);
    expect(state.bill!.payable, 330);
    expect(state.isRefusal, isFalse);
    expect(state.canPlaceOrder, isFalse);
  });

  test('placeOrder sends expected_payable; price_changed re-quotes', () async {
    orders.quotes
      ..add(() => _bill('330.00'))
      ..add(() => _bill('335.00'));
    await _settle();

    final bill = container.read(billQuoteProvider).bill!;
    await expectLater(
      container
          .read(checkoutProvider.notifier)
          .placeOrder(addressId: 'ad-1', expectedPayable: bill.payableString),
      throwsA(isA<ServerException>()),
    );
    await Future<void>.delayed(Duration.zero);

    expect(orders.expectedPayables, ['330.00']);
    expect(container.read(checkoutProvider).failure!.code, priceChangedCode);
    expect(orders.quoteCalls, hasLength(2));
    expect(container.read(billQuoteProvider).bill!.payable, 335);
  });
}
