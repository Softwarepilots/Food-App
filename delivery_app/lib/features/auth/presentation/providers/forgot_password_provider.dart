import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import 'auth_provider.dart';

enum ForgotPasswordStep { email, code }

class ForgotPasswordState extends Equatable {
  final ForgotPasswordStep step;
  final String email;
  final bool isLoading;
  final Failure? failure;

  const ForgotPasswordState({
    this.step = ForgotPasswordStep.email,
    this.email = '',
    this.isLoading = false,
    this.failure,
  });

  ForgotPasswordState copyWith({
    ForgotPasswordStep? step,
    String? email,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return ForgotPasswordState(
      step: step ?? this.step,
      email: email ?? this.email,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [step, email, isLoading, failure];
}

/// Forgot password (#77 → #78): ask for a code by email, then set a new password with it.
/// Auto-disposed, so leaving the screen starts over next time.
class ForgotPasswordNotifier extends AutoDisposeNotifier<ForgotPasswordState> {
  @override
  ForgotPasswordState build() => const ForgotPasswordState();

  /// #77. The server answers the same whether or not the email has an account, so this
  /// always moves on to the code step unless the request itself failed.
  Future<bool> requestCode(String email) async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      await ref.read(authRepositoryProvider).forgotPassword(email.trim());
      state = state.copyWith(
        isLoading: false,
        step: ForgotPasswordStep.code,
        email: email.trim(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }

  Future<bool> resendCode() => requestCode(state.email);

  void changeEmail() => state = state.copyWith(
    step: ForgotPasswordStep.email,
    clearFailure: true,
  );

  /// #78. True when the password was changed; the user then logs in with it.
  Future<bool> resetPassword({
    required String code,
    required String newPassword,
  }) async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(
            email: state.email,
            code: code.trim(),
            newPassword: newPassword,
          );
      state = state.copyWith(isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }
}

final forgotPasswordProvider =
    NotifierProvider.autoDispose<ForgotPasswordNotifier, ForgotPasswordState>(
      ForgotPasswordNotifier.new,
    );
