import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/wallet_remote_datasource.dart';
import '../../data/models/bank_account_model.dart';
import '../../data/models/payout_entry_model.dart';
import '../../data/models/wallet_model.dart';

final walletRemoteDataSourceProvider = Provider<WalletRemoteDataSource>((ref) {
  return WalletRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

/// The signed-in owner's restaurant id. The router keeps owners without a restaurant on
/// Setup, so the throw is only a guard.
Future<String> _restaurantId(Ref ref) async {
  final restaurant = await ref.read(myRestaurantProvider.future);
  if (restaurant == null) {
    throw const ServerException(
      'Set up your restaurant first.',
      code: 'not_found',
    );
  }
  return restaurant.id;
}

/// The saved payout account (#103), masked; null when none is saved yet. Like the wallet
/// and UPI ID below, the last saved reply shows first, then the fresh one.
final bankAccountProvider = StreamProvider.autoDispose<BankAccountModel?>((
  ref,
) async* {
  final restaurantId = await ref.watch(
    myRestaurantProvider.selectAsync((r) => r?.id),
  );
  if (restaurantId == null) {
    throw const ServerException(
      'Set up your restaurant first.',
      code: 'not_found',
    );
  }
  final dataSource = ref.watch(walletRemoteDataSourceProvider);
  yield* cachedStream(
    dataSource.cachedBankAccount(restaurantId),
    () => dataSource.getBankAccount(restaurantId),
  );
});

/// The wallet (#111): balance, recent entries and weekly statements.
final walletProvider = StreamProvider.autoDispose<WalletModel>((ref) async* {
  final restaurantId = await ref.watch(
    myRestaurantProvider.selectAsync((r) => r?.id),
  );
  if (restaurantId == null) {
    throw const ServerException(
      'Set up your restaurant first.',
      code: 'not_found',
    );
  }
  final dataSource = ref.watch(walletRemoteDataSourceProvider);
  yield* cachedStream(
    dataSource.cachedWallet(restaurantId),
    () => dataSource.getWallet(restaurantId),
  );
});

/// One weekly statement with its entries (#112), by statement id.
final statementProvider = FutureProvider.autoDispose
    .family<PayoutStatementModel, String>((ref, id) {
      return ref.watch(walletRemoteDataSourceProvider).getStatement(id);
    });

/// The saved payout UPI ID (#119); null when none is saved.
final upiIdProvider = StreamProvider.autoDispose<String?>((ref) async* {
  final restaurantId = await ref.watch(
    myRestaurantProvider.selectAsync((r) => r?.id),
  );
  if (restaurantId == null) {
    throw const ServerException(
      'Set up your restaurant first.',
      code: 'not_found',
    );
  }
  final dataSource = ref.watch(walletRemoteDataSourceProvider);
  yield* cachedStream(
    dataSource.cachedUpiId(restaurantId),
    () => dataSource.getUpiId(restaurantId),
  );
});

/// Save state for the bank account form (#104) and the UPI ID form (#119).
class BankAccountFormState extends Equatable {
  final bool isSaving;
  final Failure? failure;

  const BankAccountFormState({this.isSaving = false, this.failure});

  BankAccountFormState copyWith({
    bool? isSaving,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return BankAccountFormState(
      isSaving: isSaving ?? this.isSaving,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  /// The server's message for one field (e.g. `ifsc_code`), shown under that field.
  String? fieldError(String field) {
    final errors = failure?.fieldErrors[field];
    if (errors is List && errors.isNotEmpty) return errors.first.toString();
    if (errors is String) return errors;
    return null;
  }

  @override
  List<Object?> get props => [isSaving, failure];
}

/// Saves the payout account (#104), then re-reads #103 so Bank Details shows the masked
/// account exactly as the server stored it.
class BankAccountFormNotifier
    extends AutoDisposeNotifier<BankAccountFormState> {
  @override
  BankAccountFormState build() => const BankAccountFormState();

  /// True when saved; on failure the reason (and any field errors) is in `state.failure`.
  Future<bool> save(BankAccountInput input) async {
    state = state.copyWith(isSaving: true, clearFailure: true);
    try {
      final id = await _restaurantId(ref);
      await ref.read(walletRemoteDataSourceProvider).saveBankAccount(id, input);
      ref.invalidate(bankAccountProvider);
      state = const BankAccountFormState();
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }

  void clearFailure() => state = state.copyWith(clearFailure: true);
}

final bankAccountFormProvider =
    AutoDisposeNotifierProvider<BankAccountFormNotifier, BankAccountFormState>(
      BankAccountFormNotifier.new,
    );

/// Saves or removes the payout UPI ID (#119), then re-reads it so the screen shows what
/// the server stored. Field errors arrive under `upi_id`.
class UpiFormNotifier extends AutoDisposeNotifier<BankAccountFormState> {
  @override
  BankAccountFormState build() => const BankAccountFormState();

  /// [upiId] null or blank removes the UPI ID. True when saved.
  Future<bool> save(String? upiId) async {
    state = state.copyWith(isSaving: true, clearFailure: true);
    try {
      final id = await _restaurantId(ref);
      await ref.read(walletRemoteDataSourceProvider).saveUpiId(id, upiId);
      ref.invalidate(upiIdProvider);
      state = const BankAccountFormState();
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        failure: Failure.fromException(e),
      );
      return false;
    }
  }

  void clearFailure() => state = state.copyWith(clearFailure: true);
}

final upiFormProvider =
    AutoDisposeNotifierProvider<UpiFormNotifier, BankAccountFormState>(
      UpiFormNotifier.new,
    );

class PayoutLedgerState extends Equatable {
  final List<PayoutEntryModel> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final Failure? failure;

  const PayoutLedgerState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 1,
    this.failure,
  });

  PayoutLedgerState copyWith({
    List<PayoutEntryModel>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return PayoutLedgerState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
    items,
    isLoading,
    isLoadingMore,
    hasMore,
    page,
    failure,
  ];
}

/// Order earnings (#105): delivered orders newest first, with infinite scroll. A refresh
/// keeps the old rows on screen until the new page arrives.
class PayoutLedgerNotifier extends AutoDisposeNotifier<PayoutLedgerState> {
  @override
  PayoutLedgerState build() {
    Future.microtask(refresh);
    return const PayoutLedgerState(isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final id = await _restaurantId(ref);
      final result = await ref
          .read(walletRemoteDataSourceProvider)
          .getPayouts(id);
      state = PayoutLedgerState(
        items: result.items,
        hasMore: result.meta.hasMore,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final id = await _restaurantId(ref);
      final next = state.page + 1;
      final result = await ref
          .read(walletRemoteDataSourceProvider)
          .getPayouts(id, page: next);
      state = state.copyWith(
        items: [...state.items, ...result.items],
        page: next,
        hasMore: result.meta.hasMore,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        failure: Failure.fromException(e),
      );
    }
  }
}

final payoutLedgerProvider =
    AutoDisposeNotifierProvider<PayoutLedgerNotifier, PayoutLedgerState>(
      PayoutLedgerNotifier.new,
    );
