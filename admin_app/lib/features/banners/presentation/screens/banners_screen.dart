import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/banner_model.dart';
import '../../../home_categories/presentation/providers/home_category_provider.dart';
import '../providers/banner_admin_provider.dart';

class BannersScreen extends ConsumerStatefulWidget {
  const BannersScreen({super.key});

  @override
  ConsumerState<BannersScreen> createState() => _BannersScreenState();
}

class _BannersScreenState extends ConsumerState<BannersScreen> {
  String? _actingOnId;

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
  }

  Future<void> _openEditForm(BannerModel banner) async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _BannerForm(banner: banner, submitLabel: 'Save'),
          ),
        ),
      ),
    );
    if (body == null) return;
    try {
      await ref.read(bannerAdminListProvider.notifier).update(banner.id, body);
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _toggleActive(BannerModel banner) async {
    setState(() => _actingOnId = banner.id);
    try {
      await ref.read(bannerAdminListProvider.notifier).setActive(banner, !banner.isActive);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  Future<void> _delete(BannerModel banner) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove banner'),
        content: Text('Remove "${banner.title}"? This can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _actingOnId = banner.id);
    try {
      await ref.read(bannerAdminListProvider.notifier).delete(banner.id);
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _actingOnId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bannerAdminListProvider);

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AdminPageHeader(title: 'App Promo Banners'),
            const SizedBox(height: 24),
            _AddBannerCard(
              onCreate: (body) async {
                try {
                  await ref.read(bannerAdminListProvider.notifier).create(body);
                } catch (e) {
                  _showError(e);
                }
              },
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Text('Current App Banners', style: AppTextStyles.titleLarge),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.chipBackground, borderRadius: BorderRadius.circular(20)),
                  child: Text('${state.banners.length} banners', style: AppTextStyles.caption),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => ref.read(bannerAdminListProvider.notifier).refresh(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Live active promotions and interactive slider banners', style: AppTextStyles.bodySmall),
            const SizedBox(height: 16),
            _buildBody(state),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BannerAdminListState state) {
    if (state.isLoading && state.banners.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.banners.isEmpty) {
      return ErrorView(failure: state.failure!, onRetry: () => ref.read(bannerAdminListProvider.notifier).refresh());
    }
    if (state.banners.isEmpty) {
      return const EmptyView(
        title: 'No banners yet',
        message: 'Create a banner for the customer app\'s Home carousel.',
        icon: Icons.view_carousel_outlined,
      );
    }
    return Wrap(
      spacing: 20,
      runSpacing: 20,
      children: [
        for (final banner in state.banners)
          _BannerCard(
            banner: banner,
            busy: _actingOnId == banner.id,
            onEdit: () => _openEditForm(banner),
            onToggleActive: () => _toggleActive(banner),
            onDelete: () => _delete(banner),
          ),
      ],
    );
  }
}

class _AddBannerCard extends StatelessWidget {
  final Future<void> Function(Map<String, dynamic> body) onCreate;

  const _AddBannerCard({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add Promo Banner', style: AppTextStyles.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Configure promotional banners displayed on the customer app\'s Home carousel',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: 20),
          _BannerForm(banner: null, submitLabel: 'Create Banner', onInlineSubmit: onCreate),
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final BannerModel banner;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;
  final VoidCallback onDelete;

  const _BannerCard({
    required this.banner,
    required this.busy,
    required this.onEdit,
    required this.onToggleActive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = banner.imageUrl != null && banner.imageUrl!.isNotEmpty;
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 5))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          hasImage
              ? AppNetworkImage(url: banner.imageUrl, width: double.infinity, height: 140)
              : Container(
                  width: double.infinity,
                  height: 140,
                  color: banner.color,
                  child: Icon(iconForBanner(banner.iconName), color: Colors.white, size: 36),
                ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(banner.title, style: AppTextStyles.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  banner.subtitle?.isNotEmpty == true ? banner.subtitle! : 'Sort order: ${banner.sortOrder}',
                  style: AppTextStyles.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (banner.linkType != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Opens: ${_linkLabels[banner.linkType] ?? banner.linkType}',
                    style: AppTextStyles.caption.copyWith(color: AppColors.primary),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    InkWell(
                      onTap: busy ? null : onToggleActive,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (banner.isActive ? AppColors.success : AppColors.textDisabled).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          banner.isActive ? 'Active' : 'Inactive',
                          style: AppTextStyles.caption.copyWith(
                            color: banner.isActive ? AppColors.success : AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: busy ? null : onEdit,
                    ),
                    TextButton(
                      onPressed: busy ? null : onDelete,
                      style: TextButton.styleFrom(foregroundColor: AppColors.error),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared create/edit form body. Used inline (no chrome) on the page for
/// "New banner", and inside a [Dialog] for editing an existing one.
class _BannerForm extends ConsumerStatefulWidget {
  final BannerModel? banner;
  final String submitLabel;
  final Future<void> Function(Map<String, dynamic> body)? onInlineSubmit;

  const _BannerForm({required this.banner, required this.submitLabel, this.onInlineSubmit});

  @override
  ConsumerState<_BannerForm> createState() => _BannerFormState();
}

class _BannerFormState extends ConsumerState<_BannerForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _subtitle;
  late final TextEditingController _sortOrder;
  late final TextEditingController _imageUrl;
  late String _iconName;
  late Color _color;
  String? _linkType;
  String? _linkValue;
  bool _uploading = false;
  bool _submitting = false;

  bool get _isEdit => widget.banner != null;

  static const List<Color> _palette = [
    AppColors.primary,
    AppColors.secondaryDark,
    AppColors.success,
    AppColors.warning,
    AppColors.error,
    Color(0xFF2E5A88),
  ];

  @override
  void initState() {
    super.initState();
    final b = widget.banner;
    _title = TextEditingController(text: b?.title ?? '');
    _subtitle = TextEditingController(text: b?.subtitle ?? '');
    _sortOrder = TextEditingController(text: '${b?.sortOrder ?? 0}');
    _imageUrl = TextEditingController(text: b?.imageUrl ?? '');
    _imageUrl.addListener(() => setState(() {}));
    _iconName = b?.iconName ?? 'local_offer';
    _color = b?.color ?? AppColors.primary;
    _linkType = b?.linkType;
    _linkValue = b?.linkValue;
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _sortOrder.dispose();
    _imageUrl.dispose();
    super.dispose();
  }

  String get _hexColor => '#${(_color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;

    setState(() => _uploading = true);
    try {
      final url = await ref
          .read(bannerAdminRemoteDataSourceProvider)
          .uploadImage(file.bytes!, file.name, _contentTypeFor(file.extension));
      _imageUrl.text = url;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  String _contentTypeFor(String? extension) {
    switch (extension?.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }

  Map<String, dynamic> _body() => <String, dynamic>{
        'title': _title.text.trim(),
        'subtitle': _subtitle.text.trim().isEmpty ? null : _subtitle.text.trim(),
        'icon_name': _iconName,
        'background_color': _hexColor,
        'image_url': _imageUrl.text.trim().isEmpty ? null : _imageUrl.text.trim(),
        'sort_order': int.tryParse(_sortOrder.text.trim()) ?? 0,
        // Sent every time: null takes the link off (migration 0014).
        'link_type': _linkType,
        'link_value': _linkType == 'offers' ? null : _linkValue,
      };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final body = _body();

    if (widget.onInlineSubmit == null) {
      Navigator.of(context).pop(body);
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.onInlineSubmit!(body);
      if (!mounted) return;
      _title.clear();
      _subtitle.clear();
      _sortOrder.text = '0';
      _imageUrl.clear();
      setState(() {
        _iconName = 'local_offer';
        _color = AppColors.primary;
        _linkType = null;
        _linkValue = null;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isEdit) ...[
            Text('Edit banner', style: AppTextStyles.titleLarge),
            const SizedBox(height: 16),
          ],
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              SizedBox(
                width: 320,
                child: TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Banner Title *', hintText: 'e.g. 50% Off On Biryani'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ),
              SizedBox(
                width: 320,
                child: TextFormField(
                  controller: _subtitle,
                  decoration: const InputDecoration(labelText: 'Subtitle (optional)'),
                ),
              ),
              SizedBox(
                width: 140,
                child: TextFormField(
                  controller: _sortOrder,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Sort order'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Icon', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in bannerIcons.entries)
                _IconChoice(icon: entry.value, selected: _iconName == entry.key, onTap: () => setState(() => _iconName = entry.key)),
            ],
          ),
          const SizedBox(height: 16),
          Text('Background colour', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final color in _palette)
                _ColorChoice(
                  color: color,
                  selected: _color.toARGB32() == color.toARGB32(),
                  onTap: () => setState(() => _color = color),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Image (optional)', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _imageUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://… or upload a photo',
                    helperText: 'Replaces the icon tile on the Home carousel.',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickAndUpload,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                icon: _uploading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.upload_outlined, size: 18),
                label: const Text('Upload'),
              ),
            ],
          ),
          if (_imageUrl.text.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            AppNetworkImage(url: _imageUrl.text.trim(), width: double.infinity, height: 100, borderRadius: BorderRadius.circular(12)),
          ],
          const SizedBox(height: 16),
          Text('When tapped, open', style: AppTextStyles.bodyMedium),
          const SizedBox(height: 8),
          _LinkPicker(
            linkType: _linkType,
            linkValue: _linkValue,
            onChanged: (type, value) => setState(() {
              _linkType = type;
              _linkValue = value;
            }),
          ),
          const SizedBox(height: 24),
          if (widget.onInlineSubmit != null)
            SizedBox(
              width: 220,
              child: AppButton(
                label: widget.submitLabel,
                icon: Icons.add,
                isLoading: _submitting,
                onPressed: _submit,
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(onPressed: _submit, child: Text(widget.submitLabel)),
              ],
            ),
        ],
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _IconChoice({required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withValues(alpha: 0.12) : AppColors.chipBackground,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: AppColors.primary, width: 1.5) : null,
        ),
        child: Icon(icon, color: selected ? AppColors.primary : AppColors.textSecondary, size: 20),
      ),
    );
  }
}

class _ColorChoice extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorChoice({required this.color, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: selected ? Border.all(color: AppColors.textPrimary, width: 2) : null,
        ),
        child: selected ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
      ),
    );
  }
}

const Map<String, String> _linkLabels = {
  'restaurant': 'a restaurant',
  'category': 'a category',
  'offers': 'the Offers screen',
};

/// "When tapped, open": nothing, a live restaurant, a Home category or the customer
/// app's Offers screen. The server re-checks the restaurant / category on save.
class _LinkPicker extends ConsumerWidget {
  final String? linkType;
  final String? linkValue;
  final void Function(String? type, String? value) onChanged;

  const _LinkPicker({required this.linkType, required this.linkValue, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 240,
          child: DropdownButtonFormField<String?>(
            initialValue: linkType,
            decoration: const InputDecoration(labelText: 'Opens'),
            items: const [
              DropdownMenuItem(value: null, child: Text('Nothing (display only)')),
              DropdownMenuItem(value: 'restaurant', child: Text('A restaurant')),
              DropdownMenuItem(value: 'category', child: Text('A category')),
              DropdownMenuItem(value: 'offers', child: Text('Offers screen')),
            ],
            onChanged: (type) => onChanged(type, null),
          ),
        ),
        if (linkType == 'restaurant') SizedBox(width: 320, child: _restaurantField(ref)),
        if (linkType == 'category') SizedBox(width: 320, child: _categoryField(ref)),
      ],
    );
  }

  Widget _restaurantField(WidgetRef ref) {
    final async = ref.watch(bannerLinkRestaurantsProvider);
    final restaurants = async.valueOrNull ?? const [];
    final known = restaurants.any((r) => r.id == linkValue);
    return DropdownButtonFormField<String>(
      key: ValueKey('restaurant-${restaurants.length}'),
      initialValue: known ? linkValue : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Restaurant',
        helperText: async.isLoading ? 'Loading restaurants…' : 'Approved and active only',
      ),
      items: [
        for (final r in restaurants) DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis)),
      ],
      validator: (v) => v == null ? 'Pick a restaurant' : null,
      onChanged: (id) => onChanged('restaurant', id),
    );
  }

  Widget _categoryField(WidgetRef ref) {
    final categories = ref.watch(homeCategoryProvider).categories;
    final known = categories.any((c) => c.slug == linkValue);
    return DropdownButtonFormField<String>(
      key: ValueKey('category-${categories.length}'),
      initialValue: known ? linkValue : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Category'),
      items: [
        for (final c in categories) DropdownMenuItem(value: c.slug, child: Text(c.name)),
      ],
      validator: (v) => v == null ? 'Pick a category' : null,
      onChanged: (slug) => onChanged('category', slug),
    );
  }
}
