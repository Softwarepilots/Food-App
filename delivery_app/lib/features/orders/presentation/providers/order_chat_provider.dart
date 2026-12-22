import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../data/models/order_message_model.dart';
import 'available_orders_provider.dart';

class OrderChatState extends Equatable {
  final bool isLoading;
  final bool isSending;
  final bool canSend;
  final String? status;
  final List<OrderMessageModel> messages;

  /// Set when loading or sending fails. With messages on screen the UI shows a SnackBar.
  final Failure? failure;

  const OrderChatState({
    this.isLoading = true,
    this.isSending = false,
    this.canSend = false,
    this.status,
    this.messages = const [],
    this.failure,
  });

  OrderChatState copyWith({
    bool? isLoading,
    bool? isSending,
    bool? canSend,
    String? status,
    List<OrderMessageModel>? messages,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return OrderChatState(
      isLoading: isLoading ?? this.isLoading,
      isSending: isSending ?? this.isSending,
      canSend: canSend ?? this.canSend,
      status: status ?? this.status,
      messages: messages ?? this.messages,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    isSending,
    canSend,
    status,
    messages,
    failure,
  ];
}

/// Chat with the customer (#75 / #76). Polls every [AppConstants.chatPollInterval]
/// for messages newer than the last one shown, while the chat is open; stops once the
/// order is finished. Auto-disposed with the chat screen, which also cancels the timer.
class OrderChatNotifier
    extends AutoDisposeFamilyNotifier<OrderChatState, String> {
  Timer? _pollTimer;
  bool _disposed = false;

  @override
  OrderChatState build(String arg) {
    ref.onDispose(() {
      _disposed = true;
      _pollTimer?.cancel();
    });
    Future.microtask(_poll);
    return const OrderChatState();
  }

  /// Appends [incoming] after [current], skipping ids already shown (a sent message can
  /// also come back from the next poll).
  static List<OrderMessageModel> merge(
    List<OrderMessageModel> current,
    List<OrderMessageModel> incoming,
  ) {
    if (incoming.isEmpty) return current;
    final seen = {for (final m in current) m.id};
    return [...current, ...incoming.where((m) => !seen.contains(m.id))];
  }

  Future<void> _poll() async {
    _pollTimer?.cancel();
    final after = state.messages.isEmpty ? null : state.messages.last.id;
    try {
      final chat = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .getChat(arg, after: after);
      if (_disposed) return;
      state = state.copyWith(
        isLoading: false,
        canSend: chat.canSend,
        status: chat.status,
        messages: merge(state.messages, chat.messages),
        clearFailure: true,
      );
      if (!chat.canSend) return; // finished: the thread won't change any more
    } catch (e) {
      if (_disposed) return;
      // A failed poll keeps the thread on screen and tries again; only the first load
      // shows the error view.
      state = state.copyWith(
        isLoading: false,
        failure: state.messages.isEmpty ? Failure.fromException(e) : null,
      );
      if (state.messages.isEmpty) return;
    }
    // Cancel again: a send can start a second poll while this one was in flight.
    _pollTimer?.cancel();
    _pollTimer = Timer(AppConstants.chatPollInterval, _poll);
  }

  Future<void> retry() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    await _poll();
  }

  /// Sends [text] (trimmed). Returns true when it was saved, so the composer can clear.
  Future<bool> send(String text) async {
    final body = text.trim();
    if (body.isEmpty || state.isSending) return false;
    state = state.copyWith(isSending: true, clearFailure: true);
    try {
      final message = await ref
          .read(deliveryOrderRemoteDataSourceProvider)
          .sendMessage(arg, body);
      if (_disposed) return true;
      state = state.copyWith(
        isSending: false,
        messages: merge(state.messages, [message]),
      );
      return true;
    } catch (e) {
      if (_disposed) return false;
      state = state.copyWith(
        isSending: false,
        failure: Failure.fromException(e),
      );
      // A 409 means the chat just closed (order delivered): refresh to show that.
      unawaited(_poll());
      return false;
    }
  }
}

final orderChatProvider = NotifierProvider.autoDispose
    .family<OrderChatNotifier, OrderChatState, String>(OrderChatNotifier.new);
