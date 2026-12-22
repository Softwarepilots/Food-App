import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../providers/order_chat_provider.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_bubble.dart';

/// C14 → Chat with the delivery partner (#75 / #76). Open while the rider is on the way;
/// read-only once the order is delivered or cancelled.
class OrderChatScreen extends ConsumerWidget {
  final String orderId;

  /// The rider's name from Order Detail, for the app bar. Null when opened from a deep link.
  final String? partnerName;

  const OrderChatScreen({super.key, required this.orderId, this.partnerName});

  static const _quickReplies = [
    "I'm coming down",
    'Please call me',
    'Leave it at the door',
    'Where are you now?',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = orderChatProvider(orderId);
    final state = ref.watch(provider);

    ref.listen(provider, (previous, next) {
      final failure = next.failure;
      if (failure != null &&
          failure != previous?.failure &&
          next.messages.isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    });

    final Widget body;
    if (state.isLoading && state.messages.isEmpty) {
      body = const Center(child: LoadingIndicator());
    } else if (state.failure != null && state.messages.isEmpty) {
      body = ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(provider.notifier).retry(),
      );
    } else if (state.messages.isEmpty) {
      body = EmptyView(
        icon: Icons.chat_bubble_outline,
        title: 'No messages yet',
        message: state.canSend
            ? 'Say hi or send a quick reply to your delivery partner.'
            : 'Chat opens once a delivery partner picks up your order.',
      );
    } else {
      final messages = state.messages;
      // Reversed so the list starts at the newest message and grows upwards.
      body = ListView.builder(
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: messages.length,
        itemBuilder: (context, i) =>
            ChatMessageBubble(message: messages[messages.length - 1 - i]),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(partnerName ?? 'Delivery partner'),
            Text('Delivery partner', style: AppTextStyles.caption),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: body),
          if (state.canSend)
            ChatComposer(
              quickReplies: _quickReplies,
              isSending: state.isSending,
              onSend: ref.read(provider.notifier).send,
            )
          else if (!state.isLoading)
            _ClosedBanner(status: state.status),
        ],
      ),
    );
  }
}

class _ClosedBanner extends StatelessWidget {
  final String? status;

  const _ClosedBanner({this.status});

  @override
  Widget build(BuildContext context) {
    final finished = status == 'delivered' || status == 'cancelled';
    return Container(
      width: double.infinity,
      color: AppColors.chipBackground,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(
        top: false,
        child: Text(
          finished
              ? 'This order is finished, so the chat is closed.'
              : 'You can chat once a delivery partner picks up your order.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
