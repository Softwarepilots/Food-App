import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/food_model.dart';
import '../providers/menu_provider.dart';
import 'manage_categories_screen.dart';

/// Add or edit a menu item. Editing (an existing [food] is passed in) also
/// unlocks the photo upload, stock-tracking, and discount sections, since
/// those all need a food id to attach to — a brand-new dish is created bare
/// and then edited to add the rest.
class FoodFormScreen extends ConsumerStatefulWidget {
  final String restaurantId;
  final FoodModel? food;

  const FoodFormScreen({super.key, required this.restaurantId, this.food});

  bool get isEditing => food != null;

  @override
  ConsumerState<FoodFormScreen> createState() => _FoodFormScreenState();
}

class _FoodFormScreenState extends ConsumerState<FoodFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.food?.name);
  late final _descriptionController = TextEditingController(text: widget.food?.description);
  late final _priceController = TextEditingController(text: widget.food?.basePrice.toStringAsFixed(2));
  late final _stockController = TextEditingController(text: (widget.food?.stockQuantity ?? 0).toString());
  late String _foodType = widget.food?.foodType ?? 'veg';
  late String? _categoryId = widget.food?.categoryId;
  late bool _trackInventory = widget.food?.trackInventory ?? false;
  bool _isSubmitting = false;
  bool _isUploadingImage = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    final notifier = ref.read(menuProvider(widget.restaurantId).notifier);
    try {
      if (widget.isEditing) {
        await notifier.updateFood(
          foodId: widget.food!.id,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          basePrice: double.parse(_priceController.text.trim()),
          foodType: _foodType,
          categoryId: _categoryId,
          trackInventory: _trackInventory,
          stockQuantity: int.tryParse(_stockController.text.trim()) ?? 0,
        );
        if (mounted) Navigator.of(context).pop();
      } else {
        await notifier.addFood(
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          basePrice: double.parse(_priceController.text.trim()),
          foodType: _foodType,
          categoryId: _categoryId,
          trackInventory: _trackInventory,
          stockQuantity: int.tryParse(_stockController.text.trim()) ?? 0,
        );
        if (mounted) Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _pickAndUploadImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() => _isUploadingImage = true);
    try {
      await ref.read(menuProvider(widget.restaurantId).notifier).uploadImage(widget.food!.id, bytes, picked.name);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _deleteFood() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this dish?'),
        content: const Text('It will no longer appear on your menu.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(menuProvider(widget.restaurantId).notifier).deleteFood(widget.food!.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  Future<void> _addDiscount() async {
    final result = await showDialog<_DiscountDraft>(
      context: context,
      builder: (context) => const _AddDiscountDialog(),
    );
    if (result == null) return;
    try {
      await ref.read(menuProvider(widget.restaurantId).notifier).addDiscount(
            foodId: widget.food!.id,
            discountType: result.discountType,
            value: result.value,
            maxDiscountAmount: result.maxDiscountAmount,
            validFrom: DateTime.now(),
            validUntil: DateTime.now().add(Duration(days: result.durationDays)),
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  Future<void> _deleteDiscount(String discountId) async {
    try {
      await ref.read(menuProvider(widget.restaurantId).notifier).deleteDiscount(widget.food!.id, discountId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Re-read the live food from the menu list (not widget.food) so uploaded
    // images / added discounts show up immediately after a refresh.
    final liveFood = widget.isEditing
        ? ref.watch(menuProvider(widget.restaurantId)).value?.firstWhere(
              (f) => f.id == widget.food!.id,
              orElse: () => widget.food!,
            )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit dish' : 'Add dish'),
        actions: [
          if (widget.isEditing)
            IconButton(icon: const Icon(Icons.delete_outline, color: AppColors.error), onPressed: _deleteFood),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.isEditing) ...[
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AppNetworkImage(
                          url: liveFood?.imageUrl,
                          width: 140,
                          height: 140,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        if (_isUploadingImage)
                          Container(
                            width: 140,
                            height: 140,
                            decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(16)),
                            child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton.icon(
                      onPressed: _isUploadingImage ? null : _pickAndUploadImage,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: Text(liveFood?.imageUrl.isNotEmpty == true ? 'Replace photo' : 'Add photo'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _nameController,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: const InputDecoration(labelText: 'Dish name'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description (optional)'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Required';
                    return double.tryParse(v.trim()) == null ? 'Enter a valid price' : null;
                  },
                  decoration: const InputDecoration(labelText: 'Price (₹)'),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _foodType,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'veg', child: Text('Vegetarian')),
                    DropdownMenuItem(value: 'non_veg', child: Text('Non-Vegetarian')),
                    DropdownMenuItem(value: 'egg', child: Text('Contains Egg')),
                    DropdownMenuItem(value: 'vegan', child: Text('Vegan')),
                  ],
                  onChanged: (value) => setState(() => _foodType = value ?? 'veg'),
                ),
                const SizedBox(height: 16),
                _CategoryField(
                  restaurantId: widget.restaurantId,
                  selectedId: _categoryId,
                  onChanged: (value) => setState(() => _categoryId = value),
                ),
                const SizedBox(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.primary,
                  title: const Text('Track stock quantity'),
                  subtitle: const Text('Automatically marks itself out of stock at zero.'),
                  value: _trackInventory,
                  onChanged: (value) => setState(() => _trackInventory = value),
                ),
                if (_trackInventory) ...[
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _stockController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Quantity in stock'),
                  ),
                ],
                const SizedBox(height: 28),
                AppButton(
                  label: widget.isEditing ? 'Save changes' : 'Add dish',
                  onPressed: _submit,
                  isLoading: _isSubmitting,
                ),
                if (widget.isEditing) ...[
                  const SizedBox(height: 32),
                  const Divider(color: AppColors.divider),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Discounts', style: AppTextStyles.titleMedium),
                      TextButton.icon(
                        onPressed: _addDiscount,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  if ((liveFood?.discounts ?? const []).isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('No discounts on this dish yet.', style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary)),
                    )
                  else
                    for (final discount in liveFood!.discounts)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.local_offer_outlined,
                          color: discount.isActive && discount.validUntil.isAfter(DateTime.now()) ? AppColors.success : AppColors.textSecondary,
                        ),
                        title: Text(discount.label),
                        subtitle: Text(
                          'Until ${Formatters.date(discount.validUntil)}',
                          style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                          onPressed: () => _deleteDiscount(discount.id),
                        ),
                      ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryField extends ConsumerWidget {
  final String restaurantId;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  const _CategoryField({required this.restaurantId, required this.selectedId, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoryListProvider(restaurantId));
    return categoriesAsync.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const SizedBox.shrink(),
      data: (categories) {
        final validSelectedId = categories.any((c) => c.id == selectedId) ? selectedId : null;
        return Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: validSelectedId,
                decoration: const InputDecoration(labelText: 'Category (optional)'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Uncategorized')),
                  for (final category in categories) DropdownMenuItem(value: category.id, child: Text(category.name)),
                ],
                onChanged: onChanged,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Manage categories',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ManageCategoriesScreen(restaurantId: restaurantId)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DiscountDraft {
  final String discountType;
  final double value;
  final double? maxDiscountAmount;
  final int durationDays;

  const _DiscountDraft({required this.discountType, required this.value, this.maxDiscountAmount, required this.durationDays});
}

class _AddDiscountDialog extends StatefulWidget {
  const _AddDiscountDialog();

  @override
  State<_AddDiscountDialog> createState() => _AddDiscountDialogState();
}

class _AddDiscountDialogState extends State<_AddDiscountDialog> {
  String _type = 'percentage';
  final _valueController = TextEditingController(text: '10');
  final _maxDiscountController = TextEditingController();
  int _durationDays = 7;

  @override
  void dispose() {
    _valueController.dispose();
    _maxDiscountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add discount'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: const [
                DropdownMenuItem(value: 'percentage', child: Text('Percentage off')),
                DropdownMenuItem(value: 'flat', child: Text('Flat amount off')),
              ],
              onChanged: (value) => setState(() => _type = value ?? 'percentage'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _valueController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: _type == 'percentage' ? 'Percentage (%)' : 'Amount (₹)'),
            ),
            if (_type == 'percentage') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _maxDiscountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Max discount amount (₹, optional)'),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _durationDays,
              decoration: const InputDecoration(labelText: 'Valid for'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('1 day')),
                DropdownMenuItem(value: 3, child: Text('3 days')),
                DropdownMenuItem(value: 7, child: Text('1 week')),
                DropdownMenuItem(value: 30, child: Text('1 month')),
              ],
              onChanged: (value) => setState(() => _durationDays = value ?? 7),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            final value = double.tryParse(_valueController.text.trim());
            if (value == null) return;
            final maxDiscount = double.tryParse(_maxDiscountController.text.trim());
            Navigator.pop(
              context,
              _DiscountDraft(discountType: _type, value: value, maxDiscountAmount: maxDiscount, durationDays: _durationDays),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
