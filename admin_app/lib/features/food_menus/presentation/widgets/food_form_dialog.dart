import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/food_menu_model.dart';
import '../providers/food_menu_provider.dart';

/// What the Add/Edit Dish dialog hands back: the #80/#81 body and an optional new photo.
class FoodFormResult {
  final Map<String, dynamic> body;
  final PickedImage? image;

  const FoodFormResult(this.body, this.image);
}

/// Add Dish (no `food`) or Edit Dish. Pops a [FoodFormResult], or null on cancel.
Future<FoodFormResult?> showFoodFormDialog(
  BuildContext context, {
  AdminFoodModel? food,
  required List<MenuCategoryModel> categories,
  required Future<MenuCategoryModel> Function(String name) onCreateCategory,
}) {
  return showDialog<FoodFormResult>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: _FoodForm(food: food, categories: categories, onCreateCategory: onCreateCategory),
      ),
    ),
  );
}

class _FoodForm extends StatefulWidget {
  final AdminFoodModel? food;
  final List<MenuCategoryModel> categories;
  final Future<MenuCategoryModel> Function(String name) onCreateCategory;

  const _FoodForm({required this.food, required this.categories, required this.onCreateCategory});

  @override
  State<_FoodForm> createState() => _FoodFormState();
}

class _FoodFormState extends State<_FoodForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _discount;
  late final TextEditingController _gst;
  late List<MenuCategoryModel> _categories;
  late String _foodType;
  String? _categoryId;
  late bool _isAvailable;
  late bool _isBestseller;
  PickedImage? _image;
  bool _creatingCategory = false;

  bool get _isEdit => widget.food != null;

  static String _money(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    final f = widget.food;
    _name = TextEditingController(text: f?.name ?? '');
    _description = TextEditingController(text: f?.description ?? '');
    _price = TextEditingController(text: f == null ? '' : _money(f.basePrice));
    _discount = TextEditingController(text: f == null ? '0' : _money(f.discountAmount));
    _gst = TextEditingController(text: f == null ? '5' : _money(f.gstRate));
    _categories = [...widget.categories];
    _foodType = f?.foodType ?? 'veg';
    _categoryId = f?.categoryId;
    _isAvailable = f?.isAvailable ?? true;
    _isBestseller = f?.isBestseller ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _discount.dispose();
    _gst.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;
    setState(() {
      _image = PickedImage(
        bytes: file.bytes!,
        filename: file.name,
        contentType: PickedImage.contentTypeFor(file.extension),
      );
    });
  }

  Future<void> _newCategory() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Category name', hintText: 'e.g. Starters'),
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(controller.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    setState(() => _creatingCategory = true);
    try {
      final category = await widget.onCreateCategory(name);
      if (!mounted) return;
      setState(() {
        _categories = [..._categories, category];
        _categoryId = category.id;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _creatingCategory = false);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final f = widget.food;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      // Strings keep exact decimals; the API parses them as Decimal.
      'base_price': _price.text.trim(),
      'discount_amount': _discount.text.trim().isEmpty ? '0' : _discount.text.trim(),
      'gst_rate': _gst.text.trim(),
      'food_type': _foodType,
      'category_id': _categoryId,
      'is_available': _isAvailable,
      'is_bestseller': _isBestseller,
    };
    if (f != null) {
      // PATCH sends only what changed, so the audit log shows the real edit.
      final before = <String, dynamic>{
        'name': f.name,
        'description': f.description,
        'base_price': _money(f.basePrice),
        'discount_amount': _money(f.discountAmount),
        'gst_rate': _money(f.gstRate),
        'food_type': f.foodType,
        'category_id': f.categoryId,
        'is_available': f.isAvailable,
        'is_bestseller': f.isBestseller,
      };
      body.removeWhere((key, value) {
        final old = before[key];
        if (value is String && old is String && double.tryParse(value) != null && double.tryParse(old) != null) {
          return double.parse(value) == double.parse(old);
        }
        return value == old;
      });
    }
    Navigator.of(context).pop(FoodFormResult(body, _image));
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(_price.text.trim());
    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_isEdit ? 'Edit dish' : 'Add dish', style: AppTextStyles.titleLarge),
            const SizedBox(height: 20),
            _PhotoPicker(image: _image, currentUrl: widget.food?.imageUrl, onPick: _pickImage),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              maxLength: 200,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Dish name *'),
              validator: (v) => Validators.required(v, fieldName: 'Dish name'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: 150,
                  child: TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Price *', prefixText: '₹ '),
                    onChanged: (_) => setState(() {}),
                    validator: (v) => Validators.amount(v, fieldName: 'Price'),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: TextFormField(
                    controller: _discount,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Discount', prefixText: '₹ '),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => Validators.amount(v, fieldName: 'Discount', allowZero: true, below: price),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: TextFormField(
                    controller: _gst,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'GST *', suffixText: '%'),
                    validator: (v) => Validators.percent(v, max: 28, fieldName: 'GST'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<String>(
                    initialValue: _foodType,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [for (final e in foodTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() => _foodType = v ?? 'veg'),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey(_categories.length),
                    initialValue: _categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('No category')),
                      for (final c in _categories)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                ),
                TextButton.icon(
                  onPressed: _creatingCategory ? null : _newCategory,
                  icon: _creatingCategory
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.add, size: 18),
                  label: const Text('New category'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              maxLength: 1000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available to order'),
              value: _isAvailable,
              onChanged: (v) => setState(() => _isAvailable = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bestseller'),
              value: _isBestseller,
              onChanged: (v) => setState(() => _isBestseller = v),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(onPressed: _submit, child: Text(_isEdit ? 'Save' : 'Add dish')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  final PickedImage? image;
  final String? currentUrl;
  final VoidCallback onPick;

  const _PhotoPicker({required this.image, required this.currentUrl, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final Widget preview;
    if (image != null) {
      preview = ClipRRect(
        borderRadius: radius,
        child: Image.memory(image!.bytes, width: 96, height: 96, fit: BoxFit.cover),
      );
    } else if (currentUrl != null && currentUrl!.isNotEmpty) {
      preview = AppNetworkImage(url: currentUrl, width: 96, height: 96, borderRadius: radius);
    } else {
      preview = Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(color: AppColors.chipBackground, borderRadius: radius),
        child: const Icon(Icons.restaurant_menu, color: AppColors.textSecondary, size: 32),
      );
    }
    return Row(
      children: [
        preview,
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(image == null && (currentUrl ?? '').isEmpty ? 'Add photo' : 'Change photo'),
              ),
              const SizedBox(height: 6),
              Text(
                image != null ? image!.filename : 'PNG, JPEG, WEBP or GIF, up to 5 MB',
                style: AppTextStyles.caption,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
