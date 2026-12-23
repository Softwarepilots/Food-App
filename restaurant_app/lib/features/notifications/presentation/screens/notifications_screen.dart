import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../providers/notifications_provider.dart';
import '../widgets/notification_tile.dart';

/// Notifications (#94), newest first, with infinite scroll, tap-to-read (#96) and
/// "Mark all read" (#97). A tap only marks the row read: Order Details needs the whole
/// order (route extra), which a notification doesn't carry.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationListProvider);
    final notifier = ref.read(notificationListProvider.notifier);

    // With items already on screen, a failure (refresh, load more, mark all) is a SnackBar.
    ref.listen(notificationListProvider.select((s) => s.failure), (_, failure) {
      if (failure != null &&
          ref.read(notificationListProvider).items.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
      }
    });

    final hasUnread = state.items.any((n) => !n.isRead);

    final Widget body;
    if (state.items.isEmpty && state.isLoading) {
      body = const LoadingIndicator();
    } else if (state.items.isEmpty && state.failure != null) {
      body = ErrorView(failure: state.failure!, onRetry: notifier.refresh);
    } else if (state.items.isEmpty) {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: const EmptyView(
                title: 'No notifications yet',
                message:
                    'New orders, deliveries and account updates show up here.',
                icon: Icons.notifications_none_rounded,
              ),
            ),
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
              notifier.loadMore();
            }
            return false;
          },
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: state.items.length + (state.hasMore ? 1 : 0),
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: AppColors.divider),
            itemBuilder: (context, index) {
              if (index >= state.items.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: LoadingIndicator(size: 22),
                );
              }
              final item = state.items[index];
              return NotificationTile(
                notification: item,
                onTap: () => notifier.markRead(item),
              );
            },
          ),
        ),
      );
    }

    return Scaffold(
      appBar: PartnerAppBar(
        title: 'Notifications',
        leadingIcon: Icons.notifications_none_rounded,
        actions: [
          TextButton(
            onPressed: hasUnread ? notifier.markAllRead : null,
            child: Text(
              'Mark all read',
              style: AppTextStyles.labelLarge.copyWith(
                color: hasUnread
                    ? AppColors.secondary
                    : AppColors.surface.withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ),
      body: body,
    );
  }
}
