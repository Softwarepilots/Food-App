import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/models/coupon_model.dart';
import 'offers_provider.dart';

/// Create Offer's field checks. They mirror the server's #100 rules (code pattern,
/// percentage ≤ 100, positive amounts) so most mistakes are caught before the round trip;
/// the server stays the final judge and its field errors are shown too.
class OfferFormRules {
  OfferFormRules._();

  static final RegExp _code = RegExp(r'^[A-Za-z0-9_-]{3,20}$');

  static String? code(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter a coupon code';
    if (!_code.hasMatch(v)) {
      return '3-20 letters, numbers, - or _ (no spaces)';
    }
    return null;
  }

  static String? discountValue(String? value, DiscountType type) {
    final v = double.tryParse(value?.trim() ?? '');
    if (v == null || v <= 0) return 'Enter a discount above 0';
    if (type == DiscountType.percentage && v > 100) {
      return "A percentage can't be over 100";
    }
    return null;
  }

  /// Optional (empty is fine); when given, a positive amount.
  static String? optionalAmount(String? value, {bool allowZero = false}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final v = double.tryParse(text);
    if (v == null || v < 0 || (!allowZero && v == 0)) {
      return allowZero ? 'Enter 0 or more' : 'Enter an amount above 0';
    }
    return null;
  }

  /// The first server error for [field] (#100's `details`), or null.
  static String? serverError(Failure? failure, String field) {
    final errors = failure?.fieldErrors[field];
    if (errors is List && errors.isNotEmpty) return errors.first.toString();
    if (errors is String) return errors;
    return null;
  }
}

class CreateOfferState extends Equatable {
  final bool isSubmitting;
  final Failure? failure;

  const CreateOfferState({this.isSubmitting = false, this.failure});

  CreateOfferState copyWith({
    bool? isSubmitting,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return CreateOfferState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [isSubmitting, failure];
}

/// Create Offer (#100).
class CreateOfferNotifier extends AutoDisposeNotifier<CreateOfferState> {
  @override
  CreateOfferState build() => const CreateOfferState();

  /// True when the offer was created. On failure the state's [Failure] carries the
  /// message and any field errors for the form.
  Future<bool> submit(CouponDraft draft) async {
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      final restaurant = await ref.read(myRestaurantProvider.future);
      if (restaurant == null) {
        throw const ServerException(
          'Set up your restaurant first.',
          code: 'not_found',
        );
      }
      await ref
          .read(offerRemoteDataSourceProvider)
          .createCoupon(restaurant.id, draft);
      // The list (if open underneath) reloads with the new offer on top.
      ref.invalidate(offersProvider);
      state = state.copyWith(isSubmitting: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }
}

final createOfferProvider =
    NotifierProvider.autoDispose<CreateOfferNotifier, CreateOfferState>(
      CreateOfferNotifier.new,
    );
