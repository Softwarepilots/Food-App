import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/pilot_settings_local_datasource.dart';

final pilotSettingsLocalDataSourceProvider = Provider<PilotSettingsLocalDataSource>((ref) {
  return PilotSettingsLocalDataSource();
});

class PilotSettings extends Equatable {
  /// Go online as soon as the app opens (Home applies it once per launch).
  final bool autoOnline;

  /// Play a sound / vibrate when a New Order Request appears.
  final bool notificationSound;

  const PilotSettings({this.autoOnline = false, this.notificationSound = true});

  PilotSettings copyWith({bool? autoOnline, bool? notificationSound}) => PilotSettings(
        autoOnline: autoOnline ?? this.autoOnline,
        notificationSound: notificationSound ?? this.notificationSound,
      );

  @override
  List<Object?> get props => [autoOnline, notificationSound];
}

class PilotSettingsNotifier extends AsyncNotifier<PilotSettings> {
  @override
  Future<PilotSettings> build() async {
    final local = ref.read(pilotSettingsLocalDataSourceProvider);
    return PilotSettings(autoOnline: await local.autoOnline, notificationSound: await local.notificationSound);
  }

  Future<void> setAutoOnline(bool value) async {
    state = AsyncData((state.valueOrNull ?? const PilotSettings()).copyWith(autoOnline: value));
    await ref.read(pilotSettingsLocalDataSourceProvider).setAutoOnline(value);
  }

  Future<void> setNotificationSound(bool value) async {
    state = AsyncData((state.valueOrNull ?? const PilotSettings()).copyWith(notificationSound: value));
    await ref.read(pilotSettingsLocalDataSourceProvider).setNotificationSound(value);
  }
}

final pilotSettingsProvider = AsyncNotifierProvider<PilotSettingsNotifier, PilotSettings>(PilotSettingsNotifier.new);
