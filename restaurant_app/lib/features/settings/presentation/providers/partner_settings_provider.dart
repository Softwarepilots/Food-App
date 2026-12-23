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

  const PartnerSettings({this.newOrderSound = true});

  PartnerSettings copyWith({bool? newOrderSound}) =>
      PartnerSettings(newOrderSound: newOrderSound ?? this.newOrderSound);

  @override
  List<Object?> get props => [newOrderSound];
}

/// Settings switches. The switch moves at once and the value is saved in the background,
/// so a slow keychain never makes the toggle feel stuck.
class PartnerSettingsNotifier extends AsyncNotifier<PartnerSettings> {
  @override
  Future<PartnerSettings> build() async {
    final local = ref.read(partnerSettingsLocalDataSourceProvider);
    return PartnerSettings(newOrderSound: await local.newOrderSound);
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
}

final partnerSettingsProvider =
    AsyncNotifierProvider<PartnerSettingsNotifier, PartnerSettings>(
      PartnerSettingsNotifier.new,
    );
