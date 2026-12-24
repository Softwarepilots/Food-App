import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/partner_settings_local_datasource.dart';

final partnerSettingsLocalDataSourceProvider =
    Provider<PartnerSettingsLocalDataSource>((ref) {
      return PartnerSettingsLocalDataSource();
    });

class PartnerSettings extends Equatable {
  /// Play a sound when the New Order popup appears (read it with
  /// `ref.read(partnerSettingsProvider).valueOrNull?.newOrderSound ?? true`).
  final bool newOrderSound;

  /// Accept new orders with the restaurant's usual prep time instead of popping the New
  /// Order Request. On this phone only, and only while the app is open (the order poll
  /// runs in the app; nothing accepts orders server-side).
  final bool autoAcceptOrders;

  const PartnerSettings({
    this.newOrderSound = true,
    this.autoAcceptOrders = false,
  });

  PartnerSettings copyWith({bool? newOrderSound, bool? autoAcceptOrders}) =>
      PartnerSettings(
        newOrderSound: newOrderSound ?? this.newOrderSound,
        autoAcceptOrders: autoAcceptOrders ?? this.autoAcceptOrders,
      );

  @override
  List<Object?> get props => [newOrderSound, autoAcceptOrders];
}

/// Settings switches. The switch moves at once and the value is saved in the background,
/// so a slow keychain never makes the toggle feel stuck.
class PartnerSettingsNotifier extends AsyncNotifier<PartnerSettings> {
  @override
  Future<PartnerSettings> build() async {
    final local = ref.read(partnerSettingsLocalDataSourceProvider);
    return PartnerSettings(
      newOrderSound: await local.newOrderSound,
      autoAcceptOrders: await local.autoAcceptOrders,
    );
  }

  Future<void> setNewOrderSound(bool value) async {
    state = AsyncData(
      (state.valueOrNull ?? const PartnerSettings()).copyWith(
        newOrderSound: value,
      ),
    );
    await ref
        .read(partnerSettingsLocalDataSourceProvider)
        .setNewOrderSound(value);
  }

  Future<void> setAutoAcceptOrders(bool value) async {
    state = AsyncData(
      (state.valueOrNull ?? const PartnerSettings()).copyWith(
        autoAcceptOrders: value,
      ),
    );
    await ref
        .read(partnerSettingsLocalDataSourceProvider)
        .setAutoAcceptOrders(value);
  }
}

final partnerSettingsProvider =
    AsyncNotifierProvider<PartnerSettingsNotifier, PartnerSettings>(
      PartnerSettingsNotifier.new,
    );
