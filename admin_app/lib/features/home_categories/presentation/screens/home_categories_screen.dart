import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../food_menus/presentation/providers/food_menu_provider.dart';
import '../../data/models/home_category_model.dart';
import '../providers/home_category_provider.dart';

/// A13 Home Categories: the customer app's "What's on your mind?" tiles. Upload a photo,
/// rename, reorder, add or delete. Every change is audited server-side.
class HomeCategoriesScreen extends ConsumerStatefulWidget {
  const HomeCategoriesScreen({super.key});

  @override
  ConsumerState<HomeCategoriesScreen> createState() => _HomeCategoriesScreenState();
}

class _HomeCategoriesScreenState extends ConsumerState<HomeCategoriesScreen> {
  final Set<String> _busy = {};

  HomeCategoryNotifier get _notifier => ref.read(homeCategoryProvider.notifier);

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(String id, Future<void> Function() action, {String? done}) async {
    setState(() => _busy.add(id));
    try {
      await action();
      if (done != null) _show(done);
    } catch (e) {
      _show(Failure.fromException(e).message);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _uploadPhoto(HomeCategoryModel c) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final file = picked?.files.single;
    if (file == null || file.bytes == null) return;
    await _run(
      c.id,
      () => _notifier.uploadImage(c.id, file.bytes!, file.name, PickedImage.contentTypeFor(file.extension)),
      done: 'Photo updated for ${c.name}.',
    );
  }

  Future<void> _openForm({HomeCategoryModel? category}) async {
    final result = await showDialog<(String, int?)>(
      context: context,
      builder: (_) => _CategoryFormDialog(category: category),
    );
    if (result == null) return;
    final (name, order) = result;
    if (category == null) {
      await _run('new', () => _notifier.create(name, sortOrder: order), done: 'Category added. Now upload its photo.');
    } else {
      await _run(
        category.id,
        () => _notifier.update(
          category.id,
          name: name == category.name ? null : name,
          sortOrder: order == category.sortOrder ? null : order,
        ),
      );
    }
  }

  Future<void> _delete(HomeCategoryModel c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category'),
        content: Text(
          'Delete "${c.name}"? It disappears from the customer Home screen'
          '${c.restaurantCount > 0 ? ' and ${c.restaurantCount} restaurant link(s) are removed' : ''}. '
          'Restaurants and dishes are not changed.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await _run(c.id, () => _notifier.delete(c.id), done: '${c.name} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeCategoryProvider);
    final withoutPhoto = state.categories.where((c) => !c.hasPhoto).length;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _notifier.refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Home Categories',
                actions: [
                  IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _notifier.refresh),
                  FilledButton.icon(
                    onPressed: _busy.contains('new') ? null : () => _openForm(),
                    icon: _busy.contains('new')
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.add),
                    label: const Text('Add category'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'The "What\'s on your mind?" tiles in the customer app, in this order. Tap a photo to upload or '
                'replace it: a square food photo (at least 400×400) on a plain background looks best. '
                'Tiles without a photo show an emoji.',
                style: AppTextStyles.bodySmall,
              ),
              if (state.categories.isNotEmpty && withoutPhoto > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$withoutPhoto of ${state.categories.length} categories still need a photo.',
                    style: AppTextStyles.bodySmall.copyWith(color: AppColors.textPrimary),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              _buildBody(state),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(HomeCategoryState state) {
    if (state.isLoading && state.categories.isEmpty) return const LoadingIndicator();
    if (state.failure != null && state.categories.isEmpty) {
      return ErrorView(failure: state.failure!, onRetry: _notifier.refresh);
    }
    if (state.categories.isEmpty) {
      return EmptyView(
        title: 'No categories',
        message: 'Add the first "What\'s on your mind?" tile.',
        icon: Icons.category_outlined,
        action: FilledButton.icon(onPressed: _openForm, icon: const Icon(Icons.add), label: const Text('Add category')),
      );
    }
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        for (final c in state.categories)
          _CategoryCard(
            category: c,
            busy: _busy.contains(c.id),
            onPhoto: () => _uploadPhoto(c),
            onEdit: () => _openForm(category: c),
            onDelete: () => _delete(c),
          ),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final HomeCategoryModel category;
  final bool busy;
  final VoidCallback onPhoto;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryCard({
    required this.category,
    required this.busy,
    required this.onPhoto,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    const size = 112.0;
    return Container(
      width: 200,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Tooltip(
            message: category.hasPhoto ? 'Replace photo' : 'Upload photo',
            child: InkWell(
              onTap: busy ? null : onPhoto,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: size,
                height: size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipOval(
                      child: category.hasPhoto
                          ? AppNetworkImage(url: category.iconUrl, width: size, height: size)
                          : Container(
                              color: AppColors.chipBackground,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.add_a_photo_outlined, color: AppColors.textSecondary),
                                  const SizedBox(height: 4),
                                  Text('Upload photo', style: AppTextStyles.caption),
                                ],
                              ),
                            ),
                    ),
                    if (category.hasPhoto && !busy)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Icon(Icons.photo_camera_outlined, size: 16, color: AppColors.primary),
                        ),
                      ),
                    if (busy)
                      ClipOval(
                        child: Container(
                          color: AppColors.surface.withValues(alpha: 0.7),
                          child: const Center(
                            child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(category.name, style: AppTextStyles.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('Order ${category.sortOrder} · ${category.restaurantCount} tagged', style: AppTextStyles.caption),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Rename / reorder',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: busy ? null : onEdit,
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Add or edit a category's name and display order. Pops `(name, sortOrder)`.
class _CategoryFormDialog extends StatefulWidget {
  final HomeCategoryModel? category;

  const _CategoryFormDialog({this.category});

  @override
  State<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<_CategoryFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.category?.name ?? '');
  late final TextEditingController _order = TextEditingController(
    text: widget.category == null ? '' : '${widget.category!.sortOrder}',
  );

  @override
  void dispose() {
    _name.dispose();
    _order.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final order = _order.text.trim();
    Navigator.of(context).pop((_name.text.trim(), order.isEmpty ? null : int.parse(order)));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.category == null ? 'Add category' : 'Edit category'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Kothu Parotta'),
                validator: (v) => Validators.required(v, fieldName: 'Name'),
              ),
              TextFormField(
                controller: _order,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Display order',
                  helperText: widget.category == null ? 'Leave empty to add it at the end' : 'Lower shows first',
                ),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return widget.category == null ? null : 'Display order is required';
                  final n = int.tryParse(t);
                  return n == null || n < 0 || n > 1000 ? 'Enter a number from 0 to 1000' : null;
                },
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.category == null ? 'Add' : 'Save')),
      ],
    );
  }
}
