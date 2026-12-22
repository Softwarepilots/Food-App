import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_message_model.dart';

/// One chat bubble: mine on the right in brand maroon, theirs on the left.
class ChatMessageBubble extends StatelessWidget {
  final OrderMessageModel message;

  const ChatMessageBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.75;
    const radius = Radius.circular(16);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: mine ? AppColors.primary : AppColors.surface,
            border: mine ? null : Border.all(color: AppColors.divider),
            borderRadius: BorderRadius.only(
              topLeft: radius,
              topRight: radius,
              bottomLeft: mine ? radius : Radius.zero,
              bottomRight: mine ? Radius.zero : radius,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                message.body,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: mine ? AppColors.surface : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                Formatters.time(message.createdAt),
                style: AppTextStyles.caption.copyWith(
                  color: mine ? AppColors.secondary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
