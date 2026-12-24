import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import 'partner_provider.dart';

class UpiIdState extends Equatable {
  final bool isSaving;
  final Failure? failure;

  const UpiIdState({this.isSaving = false, this.failure});

  UpiIdState copyWith({
    bool? isSaving,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return UpiIdState(
      isSaving: isSaving ?? this.isSaving,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [isSaving, failure];
}

/// Profile → Bank Account → UPI ID (#120). Optional: an empty field removes it, so
/// payouts go to the bank account only. Unlike the bank account it stays editable after
/// verification.
class UpiIdNotifier extends AutoDisposeNotifier<UpiIdState> {
  @override
  UpiIdState build() => const UpiIdState();

  /// True when saved; on failure the reason is in `state.failure`.
  Future<bool> save(String upiId) async {
    final value = upiId.trim();
    state = state.copyWith(isSaving: true, clearFailure: true);
    try {
      final saved = await ref
          .read(partnerRemoteDataSourceProvider)
          .saveUpiId(value.isEmpty ? null : value);
      ref.read(myPartnerProfileProvider.notifier).applyUpiId(saved);
      state = const UpiIdState();
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }
}

final upiIdProvider = AutoDisposeNotifierProvider<UpiIdNotifier, UpiIdState>(
  UpiIdNotifier.new,
);
