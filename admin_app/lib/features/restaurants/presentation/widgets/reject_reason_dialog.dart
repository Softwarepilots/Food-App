import 'package:flutter/material.dart';

/// Asks for the reason behind a rejection. Returns the trimmed text, or null when cancelled.
/// The reason is required (the server refuses a blank one), so Reject with an empty field
/// says so instead of closing.
Future<String?> showRejectReasonDialog(BuildContext context, {required String title, required String hint}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RejectReasonDialog(title: title, hint: hint),
  );
}

class _RejectReasonDialog extends StatefulWidget {
  final String title;
  final String hint;

  const _RejectReasonDialog({required this.title, required this.hint});

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          maxLines: 3,
          maxLength: 500,
          validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a reason' : null,
          decoration: InputDecoration(labelText: 'Reason', hintText: widget.hint),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) Navigator.of(context).pop(_controller.text.trim());
          },
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
