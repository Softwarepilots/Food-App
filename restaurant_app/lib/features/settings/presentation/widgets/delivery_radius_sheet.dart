import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';

/// "5 km" / "No limit" for the Settings row and the sheet.
String deliveryRadiusLabel(double? km) {
  if (km == null) return 'No limit';
  final text = km == km.roundToDouble()
      ? km.round().toString()
      : km.toStringAsFixed(1);
  return '$text km';
}

/// Settings → Delivery Radius (#106): 1-30 km, or no limit. Saves from the sheet itself so
/// the button can show progress and an error without closing.
Future<void> showDeliveryRadiusSheet(BuildContext context, double? current) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _DeliveryRadiusSheet(current: current),
  );
}

class _DeliveryRadiusSheet extends ConsumerStatefulWidget {
  final double? current;

  const _DeliveryRadiusSheet({required this.current});

  @override
  ConsumerState<_DeliveryRadiusSheet> createState() =>
      _DeliveryRadiusSheetState();
}

class _DeliveryRadiusSheetState extends ConsumerState<_DeliveryRadiusSheet> {
  static const double _min = 1;
  static const double _max = 30;

  late bool _noLimit = widget.current == null;
  late double _km = (widget.current ?? 5).clamp(_min, _max).roundToDouble();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(myRestaurantProvider.notifier)
          .updateDeliveryRadius(_noLimit ? null : _km);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Delivery radius set to ${deliveryRadiusLabel(_noLimit ? null : _km)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = Failure.fromException(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Delivery Radius', style: AppTextStyles.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Customers farther than this from your restaurant won\'t see it.',
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const Key('delivery-radius-no-limit'),
            contentPadding: EdgeInsets.zero,
            title: const Text('No limit'),
            value: _noLimit,
            activeTrackColor: AppColors.success,
            onChanged: _saving ? null : (v) => setState(() => _noLimit = v),
          ),
          Center(
            child: Text(
              deliveryRadiusLabel(_noLimit ? null : _km),
              style: AppTextStyles.headlineSmall.copyWith(
                color: _noLimit ? AppColors.textSecondary : AppColors.primary,
              ),
            ),
          ),
          Slider(
            key: const Key('delivery-radius-slider'),
            value: _km,
            min: _min,
            max: _max,
            divisions: (_max - _min).round(),
            label: deliveryRadiusLabel(_km),
            activeColor: AppColors.primary,
            onChanged: _noLimit || _saving
                ? null
                : (v) => setState(() => _km = v),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
              ),
            ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Save',
            isLoading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
