import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/restaurant_document_model.dart';

/// A form field that picks one compliance document (PDF, JPG or PNG, up to
/// [AppConstants.maxDocumentBytes]) for the Setup screen. It only holds the
/// picked bytes; the upload (#54) happens when the form is submitted.
class DocumentPickerField extends FormField<PickedDocument> {
  DocumentPickerField({
    super.key,
    required String label,
    required ValueChanged<PickedDocument?> onChanged,
    super.validator,
    super.enabled,
  }) : super(
          builder: (field) => _DocumentPickerTile(label: label, field: field, onChanged: onChanged),
        );
}

class _DocumentPickerTile extends StatelessWidget {
  const _DocumentPickerTile({required this.label, required this.field, required this.onChanged});

  final String label;
  final FormFieldState<PickedDocument> field;
  final ValueChanged<PickedDocument?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: label,
        type: FileType.custom,
        allowedExtensions: AppConstants.documentExtensions,
        withReadStream: true,
      );
      final file = result?.files.single;
      if (file == null) return; // cancelled

      // Check the size before reading so a huge file isn't loaded into memory.
      if (file.size > AppConstants.maxDocumentBytes) {
        messenger?.showSnackBar(SnackBar(content: Text('$label must be ${_maxMb()} MB or smaller.')));
        return;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.readStream!) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.length > AppConstants.maxDocumentBytes) {
        messenger?.showSnackBar(SnackBar(content: Text('$label must be ${_maxMb()} MB or smaller.')));
        return;
      }
      final picked = PickedDocument(fileName: file.name, bytes: bytes);
      field.didChange(picked);
      onChanged(picked);
    } on Exception {
      messenger?.showSnackBar(const SnackBar(content: Text("Couldn't open that file. Please try another one.")));
    }
  }

  void _clear() {
    field.didChange(null);
    onChanged(null);
  }

  static int _maxMb() => AppConstants.maxDocumentBytes ~/ (1024 * 1024);

  static String _size(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final picked = field.value;
    final enabled = field.widget.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: picked == null ? 'PDF, JPG or PNG, up to ${_maxMb()} MB' : null,
            errorText: field.errorText,
            enabled: enabled,
          ),
          child: Row(
            children: [
              Icon(
                picked == null ? Icons.upload_file_outlined : Icons.description_outlined,
                color: picked == null ? AppColors.textSecondary : AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: picked == null
                    ? Text('No file chosen', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.textSecondary))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(picked.fileName, style: AppTextStyles.bodyMedium, overflow: TextOverflow.ellipsis),
                          Text(
                            _size(picked.sizeBytes),
                            style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
              ),
              if (picked != null)
                IconButton(
                  tooltip: 'Remove file',
                  icon: const Icon(Icons.close),
                  onPressed: enabled ? _clear : null,
                ),
              TextButton(
                onPressed: enabled ? () => _pick(context) : null,
                child: Text(picked == null ? 'Choose file' : 'Change'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
