import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../data/models/notification_model.dart';
import '../providers/notifications_provider.dart';
import '../widgets/notification_tile.dart';

/// Notifications (#94), newest first, with infinite scroll, tap-to-read (#96) and
/// "Mark all read" (#97).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  /// Where a tap leads, or null when the notification is informational only.
  static String? _destination(NotificationModel n) {
    switch (n.notificationType) {
      case 'order_available':
        return RoutePaths.available;
      case 'delivery_completed':
        return n.orderId == null ? null : RoutePaths.deliveries;
      default:
        return null;
    }
  }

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
                    'New orders, completed deliveries and account updates show up here.',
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
              final destination = _destination(item);
              return NotificationTile(
                notification: item,
                opensPage: destination != null,
                onTap: () {
                  notifier.markRead(item);
                  if (destination != null) context.push(destination);
                },
              );
            },
          ),
        ),
      );
    }

    return Scaffold(
      appBar: PilotAppBar(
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
