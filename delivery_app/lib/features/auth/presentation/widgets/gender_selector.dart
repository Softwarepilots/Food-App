import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Male / Female / Other chips. Values are the exact `users.gender` strings.
class GenderSelector extends StatelessWidget {
  final String? value;
  final ValueChanged<String> onChanged;

  /// Light variant for white screens (Profile); the default suits the maroon auth pages.
  final bool onLight;

  const GenderSelector({super.key, required this.value, required this.onChanged, this.onLight = false});

  static const Map<String, String> labels = {'male': 'Male', 'female': 'Female', 'other': 'Other'};
  static const Map<String, IconData> _icons = {
    'male': Icons.male_rounded,
    'female': Icons.female_rounded,
    'other': Icons.transgender_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final entry in labels.entries) ...[
          Expanded(child: _chip(entry.key, entry.value)),
          if (entry.key != labels.keys.last) const SizedBox(width: 10),
        ],
      ],
    );
  }

  Widget _chip(String key, String label) {
    final selected = value == key;
    final idle = onLight ? AppColors.textPrimary : AppColors.surface;
    final fg = selected ? AppColors.primaryDeep : idle;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(key),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.secondary
                : (onLight ? AppColors.surface : AppColors.primaryDeep.withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.secondary : (onLight ? AppColors.border : idle.withValues(alpha: 0.35)),
              width: 1.3,
            ),
          ),
          // Scales down rather than overflowing on narrow phones (three chips in ~320 pt).
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_icons[key], size: 20, color: fg),
                const SizedBox(width: 6),
                Text(label, style: AppTextStyles.labelLarge.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
