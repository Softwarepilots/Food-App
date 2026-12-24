import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/billing_admin_remote_datasource.dart';
import '../../data/models/billing_settings_model.dart';

final billingAdminRemoteDataSourceProvider =
    Provider<BillingAdminRemoteDataSource>((ref) {
      return BillingAdminRemoteDataSource(
        ref.watch(dioProvider),
        cache: ref.watch(apiCacheProvider),
      );
    });

class BillingSettingsState extends Equatable {
  final BillingSettingsModel? settings;
  final bool isLoading;
  final Failure? failure;
  final bool isSaving;

  /// The last #109 error, kept apart from [failure] so a rejected save doesn't hide the form.
  final Failure? saveFailure;

  const BillingSettingsState({
    this.settings,
    this.isLoading = false,
    this.failure,
    this.isSaving = false,
    this.saveFailure,
  });

  BillingSettingsState copyWith({
    BillingSettingsModel? settings,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
    bool? isSaving,
    Failure? saveFailure,
    bool clearSaveFailure = false,
  }) {
    return BillingSettingsState(
      settings: settings ?? this.settings,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
      isSaving: isSaving ?? this.isSaving,
      saveFailure: clearSaveFailure ? null : (saveFailure ?? this.saveFailure),
    );
  }

  @override
  List<Object?> get props => [
    settings,
    isLoading,
    failure,
    isSaving,
    saveFailure,
  ];
}

class BillingSettingsNotifier extends Notifier<BillingSettingsState> {
  @override
  BillingSettingsState build() {
    Future.microtask(load);
    // The last saved rates show at once; still `isLoading`, so Save waits for the fresh ones.
    return BillingSettingsState(
      settings: ref.read(billingAdminRemoteDataSourceProvider).cachedSettings(),
      isLoading: true,
    );
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final settings = await ref
          .read(billingAdminRemoteDataSourceProvider)
          .getSettings();
      state = state.copyWith(settings: settings, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// Returns true when #109 accepted the rates; otherwise [BillingSettingsState.saveFailure]
  /// carries the message and any field errors.
  Future<bool> save(BillingSettingsModel settings) async {
    state = state.copyWith(isSaving: true, clearSaveFailure: true);
    try {
      final saved = await ref
          .read(billingAdminRemoteDataSourceProvider)
          .saveSettings(settings);
      state = state.copyWith(settings: saved, isSaving: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isSaving: false,
        saveFailure: Failure.fromException(e),
      );
      return false;
    }
  }
}

final billingSettingsProvider =
    NotifierProvider<BillingSettingsNotifier, BillingSettingsState>(
      BillingSettingsNotifier.new,
    );
