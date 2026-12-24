import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/utils/debouncer.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../orders/data/models/bill_model.dart';
import '../../../orders/presentation/providers/order_repository_provider.dart';
import 'address_provider.dart';
import 'checkout_provider.dart';

/// The fields #107 puts the reason a cart can't be ordered in, most specific first:
/// minimum order (`items`), out of area / no map pin (`address_id`), a refused coupon
/// (`code`), a closed restaurant (`restaurant_id`).
const _reasonFields = ['items', 'address_id', 'code', 'restaurant_id'];

class BillQuoteState extends Equatable {
  /// The last bill the server gave for this cart. Kept on screen while re-quoting and
  /// after a network error, dropped when the server refuses the cart.
  final BillModel? bill;

  /// True from a change until its quote lands (debounce wait included), so Place Order
  /// never goes out with a bill the customer hasn't seen.
  final bool isLoading;
  final Failure? failure;

  const BillQuoteState({this.bill, this.isLoading = false, this.failure});

  /// The server's own words for why this cart can't be ordered (e.g. "Minimum order is
  /// ₹149. Add ₹29 more."), else the error's message.
  String? get errorMessage {
    final f = failure;
    if (f == null) return null;
    for (final field in _reasonFields) {
      final errors = f.fieldErrors[field];
      if (errors is List && errors.isNotEmpty) return errors.first.toString();
      if (errors is String && errors.isNotEmpty) return errors;
    }
    return f.message;
  }

  /// A 400 means this cart, address or coupon needs changing; anything else (offline,
  /// timeout) is worth retrying as is.
  bool get isRefusal => failure?.code == 'validation_error';

  bool get canPlaceOrder => bill != null && !isLoading && failure == null;

  BillQuoteState copyWith({
    BillModel? bill,
    bool clearBill = false,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return BillQuoteState(
      bill: clearBill ? null : (bill ?? this.bill),
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [bill, isLoading, failure];
}

/// Checkout's bill (#107): quoted on open and again, debounced, whenever the cart, the
/// delivery address or the applied coupon changes. Auto-disposed with the screen so it
/// never quotes in the background.
class BillQuoteNotifier extends AutoDisposeNotifier<BillQuoteState> {
  final _debouncer = Debouncer(delay: AppConstants.billQuoteDebounce);

  /// Only the newest quote may update the bill; an older reply arriving late is dropped.
  int _quote = 0;
  bool _disposed = false;

  @override
  BillQuoteState build() {
    ref.onDispose(() {
      _disposed = true;
      _debouncer.dispose();
    });
    ref.listen(cartProvider, (_, _) => _quoteSoon());
    ref.listen(
      addressListProvider.select((s) => s.selectedAddress?.id),
      (_, _) => _quoteSoon(),
    );
    ref.listen(
      checkoutProvider.select((s) => s.appliedCoupon?.code),
      (_, _) => _quoteSoon(),
    );
    Future.microtask(refresh);
    return const BillQuoteState(isLoading: true);
  }

  void _quoteSoon() {
    if (_disposed) return;
    state = state.copyWith(isLoading: true);
    _debouncer(refresh);
  }

  /// Quotes now (also the Retry button and the `price_changed` path). Returns the new
  /// bill, or null when there's nothing to quote or the server refused.
  Future<BillModel?> refresh() async {
    if (_disposed) return null;
    _debouncer.dispose(); // a pending debounced quote is superseded by this one
    final id = ++_quote;
    final cart = ref.read(cartProvider);
    final address = ref.read(addressListProvider).selectedAddress;
    if (cart.isEmpty || cart.restaurantId == null || address == null) {
      state = const BillQuoteState();
      return null;
    }
    state = state.copyWith(isLoading: true);
    try {
      final bill = await ref
          .read(orderRepositoryProvider)
          .quoteOrder(
            restaurantId: cart.restaurantId!,
            addressId: address.id,
            items: orderItemsPayload(cart.items),
            couponCode: ref.read(checkoutProvider).appliedCoupon?.code,
          );
      if (_disposed || id != _quote) return null;
      state = BillQuoteState(bill: bill);
      return bill;
    } catch (e) {
      if (_disposed || id != _quote) return null;
      final failure = Failure.fromException(e);
      state = BillQuoteState(
        // A refused cart has no valid bill; a lost connection leaves the last one standing.
        bill: failure.code == 'validation_error' ? null : state.bill,
        failure: failure,
      );
      return null;
    }
  }
}

final billQuoteProvider =
    NotifierProvider.autoDispose<BillQuoteNotifier, BillQuoteState>(
      BillQuoteNotifier.new,
    );
