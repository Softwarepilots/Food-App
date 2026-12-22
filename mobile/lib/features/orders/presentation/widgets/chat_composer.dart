import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Quick replies + text box + send button at the bottom of the chat. [onSend] returns
/// true when the message was saved, so the text is only cleared then.
class ChatComposer extends StatefulWidget {
  final List<String> quickReplies;
  final bool isSending;
  final Future<bool> Function(String text) onSend;

  const ChatComposer({
    super.key,
    required this.quickReplies,
    required this.isSending,
    required this.onSend,
  });

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || widget.isSending) return;
    final saved = await widget.onSend(text);
    if (saved && mounted && _controller.text == text) _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                itemCount: widget.quickReplies.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final reply = widget.quickReplies[i];
                  return ActionChip(
                    label: Text(reply, style: AppTextStyles.bodySmall),
                    backgroundColor: AppColors.chipBackground,
                    side: const BorderSide(color: AppColors.divider),
                    onPressed: widget.isSending ? null : () => _send(reply),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: AppConstants.chatMessageMaxLength,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: const InputDecoration(
                        hintText: 'Type a message',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Send',
                    onPressed: widget.isSending
                        ? null
                        : () => _send(_controller.text),
                    icon: widget.isSending
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
