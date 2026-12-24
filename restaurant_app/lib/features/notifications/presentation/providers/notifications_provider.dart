import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/notification_remote_datasource.dart';
import '../../data/models/notification_model.dart';

final notificationRemoteDataSourceProvider = Provider<NotificationRemoteDataSource>((ref) {
  return NotificationRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

/// The bell badge (#95). Polls while something watches it (Home's header); the timer is
/// cancelled when nothing does. A failed poll keeps the last count rather than erroring.
class UnreadCountNotifier extends AutoDisposeNotifier<int> {
  Timer? _timer;

  @override
  int build() {
    _timer = Timer.periodic(AppConstants.notificationsPollInterval, (_) => refresh());
    ref.onDispose(() => _timer?.cancel());
    Future.microtask(refresh);
    return ref.read(notificationRemoteDataSourceProvider).cachedUnreadCount() ?? 0;
  }

  Future<void> refresh() async {
    try {
      state = await ref.read(notificationRemoteDataSourceProvider).getUnreadCount();
    } catch (_) {
      // Keep the last count; the next poll tries again.
    }
  }

  void set(int count) => state = count;
}

final unreadNotificationsCountProvider =
    AutoDisposeNotifierProvider<UnreadCountNotifier, int>(UnreadCountNotifier.new);

class NotificationListState extends Equatable {
  final List<NotificationModel> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final Failure? failure;

  const NotificationListState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 1,
    this.failure,
  });

  NotificationListState copyWith({
    List<NotificationModel>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return NotificationListState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [items, isLoading, isLoadingMore, hasMore, page, failure];
}

/// The Notifications screen (#94), with mark-read (#96) and mark-all-read (#97). Marking
/// read updates the list and the bell badge straight away.
class NotificationListNotifier extends AutoDisposeNotifier<NotificationListState> {
  @override
  NotificationListState build() {
    Future.microtask(refresh);
    // The last saved page shows at once; the screen keeps it while the fresh one loads.
    final cached = ref.read(notificationRemoteDataSourceProvider).cachedNotifications();
    return NotificationListState(
      items: cached?.items ?? const [],
      hasMore: cached?.meta.hasMore ?? false,
      isLoading: true,
    );
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref.read(notificationRemoteDataSourceProvider).getNotifications();
      state = NotificationListState(items: result.items, hasMore: result.meta.hasMore);
    } catch (e) {
      state = state.copyWith(isLoading: false, failure: Failure.fromException(e));
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final next = state.page + 1;
      final result = await ref.read(notificationRemoteDataSourceProvider).getNotifications(page: next);
      state = state.copyWith(
        items: [...state.items, ...result.items],
        page: next,
        hasMore: result.meta.hasMore,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, failure: Failure.fromException(e));
    }
  }

  Future<void> markRead(NotificationModel notification) async {
    if (notification.isRead) return;
    _replace(notification.markedRead());
    try {
      await ref.read(notificationRemoteDataSourceProvider).markRead(notification.id);
    } catch (_) {
      // Harmless if it fails: it shows as unread again on the next refresh.
    }
    ref.read(unreadNotificationsCountProvider.notifier).refresh();
  }

  Future<void> markAllRead() async {
    state = state.copyWith(items: [for (final n in state.items) n.markedRead()]);
    ref.read(unreadNotificationsCountProvider.notifier).set(0);
    try {
      await ref.read(notificationRemoteDataSourceProvider).markAllRead();
    } catch (e) {
      state = state.copyWith(failure: Failure.fromException(e));
      await refresh();
    }
  }

  void _replace(NotificationModel updated) {
    state = state.copyWith(items: [for (final n in state.items) n.id == updated.id ? updated : n]);
  }
}

final notificationListProvider =
    AutoDisposeNotifierProvider<NotificationListNotifier, NotificationListState>(NotificationListNotifier.new);
