import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/file_link_buttons.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/restaurant_admin_model.dart';
import '../../data/models/restaurant_document_model.dart';
import '../providers/restaurant_admin_provider.dart';
import 'approval_badge.dart';
import 'reject_reason_dialog.dart';

/// The compliance files a restaurant owner uploaded, so an admin can check them
/// before approving. View opens a new tab; Download saves the file.
class RestaurantDocumentsDialog extends ConsumerWidget {
  final RestaurantAdminModel restaurant;

  const RestaurantDocumentsDialog({super.key, required this.restaurant});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documents = ref.watch(restaurantDocumentsProvider(restaurant.id));
    return AlertDialog(
      title: Text('Documents: ${restaurant.name}'),
      content: SizedBox(
        width: 560,
        child: documents.when(
          loading: () => const SizedBox(height: 160, child: LoadingIndicator()),
          error: (error, _) => SingleChildScrollView(
            child: ErrorView(
              failure: Failure.fromException(error),
              onRetry: () => ref.invalidate(restaurantDocumentsProvider(restaurant.id)),
            ),
          ),
          data: (items) => items.isEmpty
              ? const SingleChildScrollView(
                  child: EmptyView(
                    title: 'No documents',
                    message: "This restaurant hasn't uploaded any documents.",
                    icon: Icons.description_outlined,
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final document in items) _DocumentRow(restaurantId: restaurant.id, document: document),
                    ],
                  ),
                ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
    );
  }
}

class _DocumentRow extends ConsumerStatefulWidget {
  final String restaurantId;
  final RestaurantDocumentModel document;

  const _DocumentRow({required this.restaurantId, required this.document});

  @override
  ConsumerState<_DocumentRow> createState() => _DocumentRowState();
}

class _DocumentRowState extends ConsumerState<_DocumentRow> {
  bool _isSaving = false;

  RestaurantDocumentsNotifier get _notifier => ref.read(restaurantDocumentsProvider(widget.restaurantId).notifier);

  Future<void> _approve() => _save(() => _notifier.approve(widget.document));

  Future<void> _reject() async {
    final document = widget.document;
    final reason = await showRejectReasonDialog(
      context,
      title: 'Reject ${document.label}',
      hint: 'For example: the photo is blurry',
    );
    if (reason == null || !mounted) return;
    await _save(() => _notifier.reject(document, reason));
  }

  Future<void> _save(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final expiry = document.expiryDate;
    final muted = AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.description_outlined, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(document.label, style: AppTextStyles.titleMedium),
                    ApprovalBadge(status: document.verificationStatus),
                  ],
                ),
                const SizedBox(height: 4),
                SelectableText(document.documentNumber, style: AppTextStyles.bodyMedium),
                if (expiry != null) Text('Valid until ${Formatters.date(expiry)}', style: muted),
                Text([?document.originalFilename, document.sizeLabel].join(' · '), style: muted),
                if (document.rejectionReason case final reason?)
                  Text('Reason: $reason', style: AppTextStyles.bodySmall.copyWith(color: AppColors.error)),
                FileLinkButtons(
                  fileUrl: document.fileUrl,
                  downloadUrl: document.downloadUrl,
                  actions: [
                    // Both stay available after a decision (except repeating it) to fix a wrong click.
                    if (document.verificationStatus != 'approved')
                      TextButton.icon(
                        onPressed: _isSaving ? null : _approve,
                        style: TextButton.styleFrom(foregroundColor: AppColors.success),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('Approve'),
                      ),
                    if (document.verificationStatus != 'rejected')
                      TextButton.icon(
                        onPressed: _isSaving ? null : _reject,
                        style: TextButton.styleFrom(foregroundColor: AppColors.error),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Reject'),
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
