import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/cart/data/models/cart_item_model.dart';
import 'package:foodapp_customer/features/cart/presentation/providers/cart_provider.dart';
import 'package:foodapp_customer/features/checkout/data/models/coupon_model.dart';
import 'package:foodapp_customer/features/checkout/domain/repositories/coupon_repository.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/checkout_provider.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/coupon_repository_provider.dart';
import 'package:foodapp_customer/features/menu/data/models/food_model.dart';
import 'package:foodapp_customer/features/orders/data/models/order_model.dart';
import 'package:foodapp_customer/features/orders/domain/repositories/order_repository.dart';
import 'package:foodapp_customer/features/orders/presentation/providers/order_repository_provider.dart';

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

const _spice = CouponModel(
  id: 'c-1',
  code: 'SPICE20',
  description: '',
  discountType: 'percentage',
  discountValue: 20,
  minOrderValue: 0,
  restaurantId: 'r-1',
);

/// Records what #54 was asked; refuses when [refusal] is set.
class _FakeCoupons implements CouponRepository {
  final List<Map<String, Object?>> calls = [];
  String? refusal;

  @override
  Future<List<CouponModel>> getOffers() async => const [];

  @override
  Future<CouponValidationResult> validate({
    required String code,
    required double subtotal,
    String? restaurantId,
  }) async {
    calls.add({
      'code': code,
      'subtotal': subtotal,
      'restaurant_id': restaurantId,
    });
    if (refusal != null) {
      throw ValidationException(
        refusal!,
        fieldErrors: {
          'code': [refusal],
        },
      );
    }
    return const CouponValidationResult(coupon: _spice, discountAmount: 48);
  }

  @override
  Future<List<CouponModel>> getCoupons({String? restaurantId}) async => [];
}

/// Captures #24's coupon_code, then fails so no OrderModel is needed.
class _FakeOrders implements OrderRepository {
  final List<String?> couponCodes = [];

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
    couponCodes.add(couponCode);
    throw const ServerException('Restaurant is closed.', code: 'conflict');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late _FakeCoupons coupons;
  late _FakeOrders orders;
  late ProviderContainer container;

  setUp(() {
    coupons = _FakeCoupons();
    orders = _FakeOrders();
    container = ProviderContainer(
      overrides: [
        couponRepositoryProvider.overrideWithValue(coupons),
        orderRepositoryProvider.overrideWithValue(orders),
      ],
    );
    container.read(cartProvider.notifier).addItem(_dosa(2)); // ₹240
  });

  tearDown(() => container.dispose());

  test(
    'applyCoupon validates against the cart and stores the discount',
    () async {
      final applied = await container
          .read(checkoutProvider.notifier)
          .applyCoupon(' spice20 ');

      expect(applied, isTrue);
      expect(coupons.calls.single, {
        'code': 'SPICE20',
        'subtotal': 240.0,
        'restaurant_id': 'r-1',
      });
      final state = container.read(checkoutProvider);
      expect(state.appliedCoupon, _spice);
      expect(state.couponDiscount, 48);
      expect(state.isApplyingCoupon, isFalse);
      expect(state.couponError, isNull);
    },
  );

  test(
    "a refused code shows the server's message and applies nothing",
    () async {
      coupons.refusal = "This coupon isn't valid for this restaurant.";

      final applied = await container
          .read(checkoutProvider.notifier)
          .applyCoupon('OTHER10');

      expect(applied, isFalse);
      final state = container.read(checkoutProvider);
      expect(state.appliedCoupon, isNull);
      expect(state.couponDiscount, 0);
      expect(state.couponError, coupons.refusal);
    },
  );

  test('removeCoupon clears the coupon and its discount', () async {
    final notifier = container.read(checkoutProvider.notifier);
    await notifier.applyCoupon('SPICE20');
    notifier.removeCoupon();

    final state = container.read(checkoutProvider);
    expect(state.appliedCoupon, isNull);
    expect(state.couponDiscount, 0);
  });

  test('changing the cart drops the now-stale coupon', () async {
    await container.read(checkoutProvider.notifier).applyCoupon('SPICE20');
    container.read(cartProvider.notifier).addItem(_dosa(1));

    expect(container.read(checkoutProvider).appliedCoupon, isNull);
    expect(container.read(checkoutProvider).couponDiscount, 0);
  });

  test('placeOrder sends the applied coupon_code to #24', () async {
    final notifier = container.read(checkoutProvider.notifier);
    await expectLater(
      notifier.placeOrder(addressId: 'a-1'),
      throwsA(isA<ServerException>()),
    );
    await notifier.applyCoupon('SPICE20');
    await expectLater(
      notifier.placeOrder(addressId: 'a-1'),
      throwsA(isA<ServerException>()),
    );

    expect(orders.couponCodes, [null, 'SPICE20']);
  });
}
