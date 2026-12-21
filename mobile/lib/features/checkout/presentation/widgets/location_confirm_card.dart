import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../providers/location_picker_provider.dart';

/// Add Address step 1 footer: the area under the pin and **Confirm location**, which
/// is enabled only once the pin is the customer's own (GPS or a drag).
class LocationConfirmCard extends ConsumerWidget {
  final VoidCallback onConfirm;

  const LocationConfirmCard({super.key, required this.onConfirm});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(locationPickerProvider);
    final place = s.place;
    final muted = AppTextStyles.bodySmall.copyWith(
      color: AppColors.textSecondary,
    );

    final String title;
    final String subtitle;
    if (s.isLocating) {
      title = 'Finding your location…';
      subtitle = 'Hold on, this takes a few seconds.';
    } else if (!s.hasPin) {
      title = 'Move the map to your address';
      subtitle = 'Drag the map until the pin is on your door.';
    } else if (s.isResolving && place == null) {
      title = 'Looking up this spot…';
      subtitle = '';
    } else if (place == null) {
      title = 'Pinned location';
      subtitle = "We couldn't name this spot; you can type it next.";
    } else {
      title = place.title;
      subtitle = place.subtitle;
    }

    final failure = s.failure;
    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select delivery location',
                style: muted.copyWith(letterSpacing: 0.5),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.location_on, color: AppColors.primary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: AppTextStyles.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subtitle, style: muted),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (failure != null && !s.hasPin) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        failure.message,
                        style: muted.copyWith(color: AppColors.error),
                      ),
                    ),
                    // Browsers have no app-settings page; the site's permission lives in the address bar.
                    if (failure.code == 'location_denied' && !kIsWeb)
                      TextButton(
                        onPressed: ref
                            .read(locationPickerProvider.notifier)
                            .openSettings,
                        child: const Text('Settings'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              AppButton(
                label: 'Confirm location',
                onPressed: s.hasPin && !s.isLocating ? onConfirm : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
