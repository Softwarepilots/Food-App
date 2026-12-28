import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import 'restaurant_sort_sheet.dart';
import 'veg_toggle.dart';

/// What the Filters sheet hands back: the same veg / open-now / sort the search screen's
/// own buttons set, in one place (Home's filter icon opens it).
class RestaurantFilterChoice {
  final String? vegFilter;
  final bool onlyOpen;
  final RestaurantSort sort;

  const RestaurantFilterChoice({this.vegFilter, this.onlyOpen = false, this.sort = RestaurantSort.relevance});
}

/// Null when dismissed without Apply.
Future<RestaurantFilterChoice?> showRestaurantFiltersSheet(BuildContext context, RestaurantFilterChoice current) {
  return showModalBottomSheet<RestaurantFilterChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (context) => _FiltersSheet(initial: current),
  );
}

class _FiltersSheet extends StatefulWidget {
  final RestaurantFilterChoice initial;

  const _FiltersSheet({required this.initial});

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late String? _veg = widget.initial.vegFilter;
  late bool _onlyOpen = widget.initial.onlyOpen;
  late RestaurantSort _sort = widget.initial.sort;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Filters', style: AppTextStyles.titleLarge)),
                TextButton(
                  onPressed: () => setState(() {
                    _veg = null;
                    _onlyOpen = false;
                    _sort = RestaurantSort.relevance;
                  }),
                  child: const Text('Clear all'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Veg / Non-veg', style: AppTextStyles.titleMedium)),
                VegToggle(value: _veg, onChanged: (value) => setState(() => _veg = value)),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.primary,
              title: Text('Open now', style: AppTextStyles.titleMedium),
              value: _onlyOpen,
              onChanged: (value) => setState(() => _onlyOpen = value),
            ),
            const Divider(),
            Text('Sort by', style: AppTextStyles.titleMedium),
            for (final option in RestaurantSort.values)
              RadioListTile<RestaurantSort>(
                contentPadding: EdgeInsets.zero,
                value: option,
                groupValue: _sort,
                activeColor: AppColors.primary,
                title: Text(option.label, style: AppTextStyles.bodyMedium),
                onChanged: (value) => setState(() => _sort = value ?? _sort),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  RestaurantFilterChoice(vegFilter: _veg, onlyOpen: _onlyOpen, sort: _sort),
                ),
                child: const Text('Apply'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
