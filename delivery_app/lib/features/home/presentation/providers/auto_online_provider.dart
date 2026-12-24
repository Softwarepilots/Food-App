import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../profile/data/models/partner_profile_model.dart';
import '../../../profile/presentation/providers/partner_provider.dart';
import '../../../settings/presentation/providers/pilot_settings_provider.dart';

/// Settings' "Go Online Automatically": Home calls [run] when it first loads. The state is
/// whether this launch already tried, so returning to Home (or going offline by hand)
/// never switches the Pilot back on behind their back.
class AutoOnlineNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Only a verified Pilot who is offline can be switched on; one on a delivery or still
  /// waiting for verification is left alone (the server would refuse anyway).
  static bool shouldGoOnline({
    required bool autoOnline,
    required PartnerProfileModel? profile,
  }) =>
      autoOnline &&
      profile != null &&
      profile.isVerified &&
      profile.status == PartnerStatus.offline;

  /// Returns the failure to show when going online was tried and refused, else null.
  Future<Failure?> run() async {
    if (state) return null;
    state = true;
    try {
      final settings = await ref.read(pilotSettingsProvider.future);
      final profile = await ref.read(myPartnerProfileProvider.future);
      if (!shouldGoOnline(autoOnline: settings.autoOnline, profile: profile))
        return null;
      await ref.read(myPartnerProfileProvider.notifier).goOnline();
      return null;
    } catch (e) {
      return Failure.fromException(e);
    }
  }
}

final autoOnlineProvider = NotifierProvider<AutoOnlineNotifier, bool>(
  AutoOnlineNotifier.new,
);
