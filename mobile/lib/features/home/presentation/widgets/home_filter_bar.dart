import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../restaurants/presentation/widgets/restaurant_sort_sheet.dart';
import '../../../restaurants/presentation/widgets/veg_toggle.dart';

/// Home's filter row above the restaurant lists: Filters (opens the sheet on Home itself,
/// with a count of what's on), Open now, Sort's current choice, and the veg / non-veg
/// toggle on the right, like Swiggy's. Filters only Home's lists, never the search screen's.
class HomeFilterBar extends StatelessWidget {
  final String? vegFilter;
  final bool onlyOpen;
  final RestaurantSort sort;
  final VoidCallback onFilters;
  final ValueChanged<bool> onOnlyOpen;
  final ValueChanged<String?> onVeg;

  const HomeFilterBar({
    super.key,
    required this.vegFilter,
    required this.onlyOpen,
    required this.sort,
    required this.onFilters,
    required this.onOnlyOpen,
    required this.onVeg,
  });

  int get _activeCount =>
      (vegFilter == null || vegFilter!.isEmpty ? 0 : 1) +
      (onlyOpen ? 1 : 0) +
      (sort == RestaurantSort.relevance ? 0 : 1);

  @override
  Widget build(BuildContext context) {
    final count = _activeCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ActionChip(
                    avatar: const Icon(
                      Icons.tune_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      count == 0 ? 'Filters' : 'Filters ($count)',
                      style: AppTextStyles.labelLarge,
                    ),
                    onPressed: onFilters,
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('Open now', style: AppTextStyles.labelLarge),
                    selected: onlyOpen,
                    selectedColor: AppColors.chipBackground,
                    checkmarkColor: AppColors.primary,
                    onSelected: onOnlyOpen,
                  ),
                  if (sort != RestaurantSort.relevance) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(
                        Icons.swap_vert,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      label: Text(sort.label, style: AppTextStyles.labelLarge),
                      onPressed: onFilters,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          VegToggle(value: vegFilter, onChanged: onVeg),
        ],
      ),
    );
  }
}
