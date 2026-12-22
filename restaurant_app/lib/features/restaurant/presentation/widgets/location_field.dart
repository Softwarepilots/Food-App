import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/place_address_model.dart';

/// "Restaurant location" form field: opens the map picker and shows the pinned spot. Required:
/// riders and customers navigate by this pin (#71), so it can't be left out. [onPicked] lets
/// the form pre-fill Address and City from the pin.
class LocationField extends FormField<PickedLocation> {
  LocationField({
    super.key,
    super.initialValue,
    required ValueChanged<PickedLocation> onPicked,
  }) : super(
          validator: (v) => v == null ? 'Pin your restaurant on the map' : null,
          builder: (field) => _LocationFieldView(field: field, onPicked: onPicked),
        );
}

class _LocationFieldView extends StatelessWidget {
  final FormFieldState<PickedLocation> field;
  final ValueChanged<PickedLocation> onPicked;

  const _LocationFieldView({required this.field, required this.onPicked});

  Future<void> _open(BuildContext context) async {
    final picked = await context.push<PickedLocation>(RoutePaths.locationPicker, extra: field.value);
    if (picked == null) return;
    field.didChange(picked);
    onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final v = field.value;
    final hasError = field.hasError;
    final muted = AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            decoration: BoxDecoration(
              color: AppColors.chipBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: hasError ? AppColors.error : AppColors.border),
            ),
            child: Row(
              children: [
                Icon(v == null ? Icons.add_location_alt_outlined : Icons.location_on, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v == null ? 'Pin your restaurant on the map' : (v.place?.title ?? 'Location pinned'),
                        style: AppTextStyles.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        v == null
                            ? 'Uses your live location; drag to adjust.'
                            : '${v.latitude.toStringAsFixed(5)}, ${v.longitude.toStringAsFixed(5)}',
                        style: muted,
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: () => _open(context), child: Text(v == null ? 'Open map' : 'Change')),
              ],
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: Text(field.errorText!, style: AppTextStyles.bodySmall.copyWith(color: AppColors.error)),
          ),
      ],
    );
  }
}
