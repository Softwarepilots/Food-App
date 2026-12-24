import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/error/failure.dart';
import '../../../cart/data/models/cart_item_model.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../orders/data/models/order_model.dart';
import '../../../orders/presentation/providers/order_list_provider.dart';
import '../../../orders/presentation/providers/order_repository_provider.dart';
import '../../../orders/presentation/providers/payment_provider.dart';
import '../../data/models/coupon_model.dart';
import 'bill_quote_provider.dart';
import 'coupon_repository_provider.dart';

enum PaymentMethod { cashOnDelivery, online }

/// The cart as #24 and #107 take it: ids and quantities only, the server prices it.
List<Map<String, dynamic>> orderItemsPayload(List<CartItemModel> items) {
  return items
      .map(
        (item) => {
          'food_id': item.food.id,
          if (item.variant != null) 'variant_id': item.variant!.id,
          'addon_quantities': item.addonQuantities,
          'quantity': item.quantity,
          if (item.notes.isNotEmpty) 'notes': item.notes,
        },
      )
      .toList();
}

/// #24's 409 when [CheckoutNotifier.placeOrder]'s `expected_payable` no longer matches
/// the server's bill: nothing was placed.
const String priceChangedCode = 'price_changed';

extension PaymentMethodX on PaymentMethod {
  String get apiValue =>
      this == PaymentMethod.cashOnDelivery ? 'cod' : 'online';

  String get label =>
      this == PaymentMethod.cashOnDelivery ? 'Cash on Delivery' : 'Pay Online';
}

class CheckoutState extends Equatable {
  final PaymentMethod paymentMethod;
  final String notes;
  final bool isPlacingOrder;
  final Failure? failure;
  final OrderModel? placedOrder;

  /// The coupon #54 accepted for the current cart, sent as `coupon_code` with #24.
  final CouponModel? appliedCoupon;

  /// #54's preview of the discount: display-only, the placed order's own
  /// `discount_amount` is the real figure.
  final double couponDiscount;
  final bool isApplyingCoupon;

  /// #54's refusal (e.g. minimum order not met, not valid for this restaurant).
  final String? couponError;

  const CheckoutState({
    this.paymentMethod = PaymentMethod.cashOnDelivery,
    this.notes = '',
    this.isPlacingOrder = false,
    this.failure,
    this.placedOrder,
    this.appliedCoupon,
    this.couponDiscount = 0,
    this.isApplyingCoupon = false,
    this.couponError,
  });

  CheckoutState copyWith({
    PaymentMethod? paymentMethod,
    String? notes,
    bool? isPlacingOrder,
    Failure? failure,
    bool clearFailure = false,
    OrderModel? placedOrder,
    CouponModel? appliedCoupon,
    double? couponDiscount,
    bool clearCoupon = false,
    bool? isApplyingCoupon,
    String? couponError,
    bool clearCouponError = false,
  }) {
    return CheckoutState(
      paymentMethod: paymentMethod ?? this.paymentMethod,
      notes: notes ?? this.notes,
      isPlacingOrder: isPlacingOrder ?? this.isPlacingOrder,
      failure: clearFailure ? null : (failure ?? this.failure),
      placedOrder: placedOrder ?? this.placedOrder,
      appliedCoupon: clearCoupon ? null : (appliedCoupon ?? this.appliedCoupon),
      couponDiscount: clearCoupon ? 0 : (couponDiscount ?? this.couponDiscount),
      isApplyingCoupon: isApplyingCoupon ?? this.isApplyingCoupon,
      couponError: clearCouponError ? null : (couponError ?? this.couponError),
    );
  }

  @override
  List<Object?> get props => [
    paymentMethod,
    notes,
    isPlacingOrder,
    failure,
    placedOrder,
    appliedCoupon,
    couponDiscount,
    isApplyingCoupon,
    couponError,
  ];
}

class CheckoutNotifier extends Notifier<CheckoutState> {
  /// One key per order attempt. Kept after a failure, so a retry after a timeout returns
  /// the order the server may already have placed instead of a duplicate (#24).
  String? _idempotencyKey;

  @override
  CheckoutState build() {
    // #54's discount was priced for one cart; once the items or restaurant change it
    // no longer holds, so drop the coupon and let the customer apply it again.
    ref.listen(cartProvider, (prev, next) {
      if (state.appliedCoupon == null && state.couponError == null) return;
      if (prev?.subtotal != next.subtotal ||
          prev?.restaurantId != next.restaurantId) {
        state = state.copyWith(clearCoupon: true, clearCouponError: true);
      }
    });
    return const CheckoutState();
  }

  /// Validates [code] against the current cart (#54). Returns true when it applied;
  /// on refusal the server's message lands in [CheckoutState.couponError].
  Future<bool> applyCoupon(String code) async {
    final trimmed = code.trim().toUpperCase();
    final cart = ref.read(cartProvider);
    if (trimmed.isEmpty || cart.isEmpty || state.isApplyingCoupon) return false;
    state = state.copyWith(isApplyingCoupon: true, clearCouponError: true);
    try {
      final result = await ref
          .read(couponRepositoryProvider)
          .validate(
            code: trimmed,
            subtotal: cart.subtotal,
            restaurantId: cart.restaurantId,
          );
      state = state.copyWith(
        isApplyingCoupon: false,
        appliedCoupon: result.coupon,
        couponDiscount: result.discountAmount,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isApplyingCoupon: false,
        couponError: Failure.fromException(e).message,
      );
      return false;
    }
  }

  void removeCoupon() {
    state = state.copyWith(clearCoupon: true, clearCouponError: true);
  }

  void clearCouponError() {
    state = state.copyWith(clearCouponError: true);
  }

  void setPaymentMethod(PaymentMethod method) {
    state = state.copyWith(paymentMethod: method);
  }

  void setNotes(String notes) {
    state = state.copyWith(notes: notes);
  }

  /// Places the order from the current cart against [addressId], then
  /// clears the cart on success. Returns the created order.
  /// [expectedPayable] is the payable of the bill on screen (#107); when the server's
  /// price has moved it refuses with [priceChangedCode] and Checkout is re-quoted.
  Future<OrderModel> placeOrder({
    required String addressId,
    String? expectedPayable,
  }) async {
    final cart = ref.read(cartProvider);
    state = state.copyWith(isPlacingOrder: true, clearFailure: true);
    final key = _idempotencyKey ??= const Uuid().v4();
    try {
      final order = await ref
          .read(orderRepositoryProvider)
          .createOrder(
            restaurantId: cart.restaurantId!,
            addressId: addressId,
            items: orderItemsPayload(cart.items),
            paymentMethod: state.paymentMethod.apiValue,
            notes: state.notes,
            idempotencyKey: key,
            couponCode: state.appliedCoupon?.code,
            expectedPayable: expectedPayable,
          );
      _idempotencyKey = null;
      ref.read(cartProvider.notifier).clear();
      ref.invalidate(
        orderListProvider,
      ); // the new order shows on My Orders straight away (N24)
      state = state.copyWith(isPlacingOrder: false, placedOrder: order);

      if (state.paymentMethod == PaymentMethod.online) {
        // Best-effort: the order exists either way (it's priced and placed server-side
        // the same as COD), so a cancelled/lost Checkout doesn't fail this call — Order
        // Detail's "Complete Payment" covers finishing it later.
        try {
          await ref.read(paymentOrchestratorProvider).payForOrder(order);
        } catch (_) {
          // Nothing more to do here either way.
        }
      }
      return order;
    } catch (e) {
      final failure = Failure.fromException(e);
      if (failure.code == priceChangedCode) {
        // No order exists for this attempt, so the next one starts fresh; show the new bill.
        _idempotencyKey = null;
        if (ref.exists(billQuoteProvider)) {
          ref.read(billQuoteProvider.notifier).refresh();
        }
      }
      state = state.copyWith(isPlacingOrder: false, failure: failure);
      rethrow;
    }
  }
}

final checkoutProvider = NotifierProvider<CheckoutNotifier, CheckoutState>(
  CheckoutNotifier.new,
);
