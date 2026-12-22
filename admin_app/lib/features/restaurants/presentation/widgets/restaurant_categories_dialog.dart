import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/restaurant_category_model.dart';
import '../providers/restaurant_admin_provider.dart';

/// #86: the categories for one restaurant, loaded fresh each time the dialog opens.
final restaurantCategoriesProvider = FutureProvider.autoDispose.family<List<RestaurantCategoryModel>, String>(
  (ref, restaurantId) => ref.read(restaurantAdminRemoteDataSourceProvider).getCategories(restaurantId),
);

/// Pick the customer Home categories ("What's on your mind?") a restaurant appears under.
/// Saving replaces the whole set (#87). Returns true when saved.
Future<bool?> showRestaurantCategoriesDialog(
  BuildContext context, {
  required String restaurantId,
  required String name,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _RestaurantCategoriesDialog(restaurantId: restaurantId, name: name),
  );
}

class _RestaurantCategoriesDialog extends ConsumerStatefulWidget {
  final String restaurantId;
  final String name;

  const _RestaurantCategoriesDialog({required this.restaurantId, required this.name});

  @override
  ConsumerState<_RestaurantCategoriesDialog> createState() => _RestaurantCategoriesDialogState();
}

class _RestaurantCategoriesDialogState extends ConsumerState<_RestaurantCategoriesDialog> {
  Set<String>? _selected; // null until the list loads
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(restaurantAdminRemoteDataSourceProvider).setCategories(widget.restaurantId, _selected!.toList());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(restaurantCategoriesProvider(widget.restaurantId));
    return AlertDialog(
      title: Text('Categories · ${widget.name}'),
      content: SizedBox(
        width: 460,
        child: async.when(
          loading: () => const SizedBox(height: 120, child: LoadingIndicator()),
          error: (e, _) => ErrorView(
            failure: Failure.fromException(e),
            onRetry: () => ref.invalidate(restaurantCategoriesProvider(widget.restaurantId)),
          ),
          data: (categories) {
            final selected = _selected ??= {
              for (final c in categories)
                if (c.selected) c.id,
            };
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Customers find this restaurant under these chips on the Home screen '
                  '("What\'s on your mind?"). Only approved, active restaurants show up.',
                  style: AppTextStyles.bodySmall,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in categories)
                      FilterChip(
                        label: Text(c.name),
                        selected: selected.contains(c.id),
                        onSelected: _saving
                            ? null
                            : (on) => setState(() => on ? selected.add(c.id) : selected.remove(c.id)),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || _selected == null ? null : _save,
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
    );
  }
}
