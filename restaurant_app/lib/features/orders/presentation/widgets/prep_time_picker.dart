import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';

const _presets = [10, 15, 20];

/// §8's "Set preparation time" step, shown right before an order is
/// accepted: 10, 15 or 20 minutes only. Returns the chosen minutes, or null if the
/// owner backed out.
Future<int?> showPrepTimePicker(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) => const _PrepTimePickerSheet(),
  );
}

class _PrepTimePickerSheet extends StatefulWidget {
  const _PrepTimePickerSheet();

  @override
  State<_PrepTimePickerSheet> createState() => _PrepTimePickerSheetState();
}

class _PrepTimePickerSheetState extends State<_PrepTimePickerSheet> {
  int? _selected;

  void _confirm() {
    if (_selected != null) Navigator.of(context).pop(_selected);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Set preparation time', style: AppTextStyles.titleLarge),
          const SizedBox(height: 4),
          Text(
            'How long will this order take to prepare?',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final minutes in _presets)
                ChoiceChip(
                  label: Text('$minutes min'),
                  selected: _selected == minutes,
                  onSelected: (_) => setState(() => _selected = minutes),
                  selectedColor: AppColors.primary,
                  labelStyle: AppTextStyles.bodyMedium.copyWith(
                    color: _selected == minutes ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          // Disabled until a time is picked, so a tap never silently does nothing.
          AppButton(label: 'Accept order', onPressed: _selected == null ? null : _confirm),
        ],
      ),
    );
  }
}
