import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import 'partner_provider.dart';

class BankAccountState extends Equatable {
  final bool isSaving;
  final Failure? failure;

  const BankAccountState({this.isSaving = false, this.failure});

  BankAccountState copyWith({
    bool? isSaving,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return BankAccountState(
      isSaving: isSaving ?? this.isSaving,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [isSaving, failure];
}

/// Profile → Bank Account: replaces the payout account (#60). The server only allows it
/// before verification (409 after), so verified Pilots are sent to Support instead. #60
/// never returns the full number and the rider has no read endpoint, so nothing is shown back.
class BankAccountNotifier extends AutoDisposeNotifier<BankAccountState> {
  @override
  BankAccountState build() => const BankAccountState();

  /// True when saved; on failure the reason is in `state.failure`.
  Future<bool> save({
    required String accountNumber,
    required String ifscCode,
  }) async {
    state = state.copyWith(isSaving: true, clearFailure: true);
    try {
      await ref
          .read(partnerRemoteDataSourceProvider)
          .saveBankAccount(accountNumber: accountNumber, ifscCode: ifscCode);
      state = const BankAccountState();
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

final bankAccountProvider =
    AutoDisposeNotifierProvider<BankAccountNotifier, BankAccountState>(
      BankAccountNotifier.new,
    );
