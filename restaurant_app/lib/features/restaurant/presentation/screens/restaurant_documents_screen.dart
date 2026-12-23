import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../data/models/restaurant_document_model.dart';
import '../providers/restaurant_provider.dart';

/// Profile → GST / Documents: read-only view of the FSSAI / PAN / GSTIN documents sent
/// at Setup (#53) and where each stands in admin review. Opened with Navigator.push
/// (no deep link, so no route). Re-uploading isn't offered here yet.
class RestaurantDocumentsScreen extends ConsumerWidget {
  final String restaurantId;

  const RestaurantDocumentsScreen({super.key, required this.restaurantId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = restaurantDocumentsProvider(restaurantId);
    final async = ref.watch(provider);

    return Scaffold(
      appBar: const PartnerAppBar(title: 'GST / Documents'),
      body: RefreshIndicator(
        onRefresh: () => ref
            .refresh(provider.future)
            .catchError((_) => <RestaurantDocumentModel>[]),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final Widget content = async.when(
              skipLoadingOnRefresh: true,
              loading: () => const LoadingIndicator(),
              error: (e, _) => ErrorView(
                failure: Failure.fromException(e),
                onRetry: () => ref.invalidate(provider),
              ),
              data: (docs) => docs.isEmpty
                  ? const EmptyView(
                      title: 'No documents yet',
                      message: 'Documents uploaded during setup show up here.',
                      icon: Icons.description_outlined,
                    )
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: MenuCard(
                        children: [
                          for (final doc in docs) _DocumentRow(doc: doc),
                        ],
                      ),
                    ),
            );
            // Scrollable in every state so pull-to-refresh always works.
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Align(alignment: Alignment.topCenter, child: content),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DocumentRow extends StatelessWidget {
  final RestaurantDocumentModel doc;

  const _DocumentRow({required this.doc});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (doc.verificationStatus) {
      'approved' => ('Verified', AppColors.success),
      'rejected' => ('Rejected', AppColors.error),
      _ => ('Under review', AppColors.warning),
    };
    final details = [
      doc.documentNumber,
      if (doc.expiryDate != null) 'Expires ${Formatters.date(doc.expiryDate!)}',
      if (doc.rejectionReason != null && doc.rejectionReason!.isNotEmpty)
        doc.rejectionReason!,
    ].join(' · ');

    return MenuRow(
      icon: Icons.description_outlined,
      title: doc.type.label,
      subtitle: details,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: AppTextStyles.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
