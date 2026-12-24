import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/rider_document_model.dart';
import '../providers/rider_documents_provider.dart';
import 'selfie_camera_dialog.dart';

/// One Setup file: an ID card photo from the gallery, or the selfie taken live with the
/// camera. It uploads straight away.
class DocumentUploadTile extends ConsumerStatefulWidget {
  final RiderDocumentType type;

  /// What's on the server already, or null.
  final RiderDocumentModel? uploaded;

  /// Shows "Required" while nothing is uploaded (after the rider tried to submit).
  final bool showMissing;
  final bool enabled;

  /// Lets the screen hold back Submit until running uploads finish.
  final ValueChanged<bool> onBusyChanged;

  const DocumentUploadTile({
    super.key,
    required this.type,
    required this.uploaded,
    required this.showMissing,
    required this.enabled,
    required this.onBusyChanged,
  });

  @override
  ConsumerState<DocumentUploadTile> createState() => _DocumentUploadTileState();
}

class _DocumentUploadTileState extends ConsumerState<DocumentUploadTile> {
  static const int _maxMb = AppConstants.maxDocumentBytes ~/ (1024 * 1024);

  bool _isUploading = false;

  bool get _isSelfie => widget.type == RiderDocumentType.selfie;

  Future<void> _choose() async {
    final messenger = ScaffoldMessenger.of(context);
    final tooBig = SnackBar(
      content: Text('${widget.type.label} must be $_maxMb MB or smaller.'),
    );
    // The selfie is taken live with the front camera (so it shows who is signing up); the ID
    // cards are picked from the phone's photo gallery.
    final String name;
    final Uint8List bytes;
    if (_isSelfie) {
      final photo = await showSelfieCamera(context);
      if (photo == null) return;
      name = 'selfie.jpg';
      bytes = photo;
    } else {
      try {
        final result = await FilePicker.pickFiles(
          dialogTitle: widget.type.label,
          type: FileType.image,
          // Above 0 makes iOS hand over a JPEG instead of HEIC (the server takes JPG/PNG/PDF)
          // and shrinks big camera photos.
          compressionQuality: 85,
          withReadStream: true,
        );
        final file = result?.files.single;
        if (file == null) return; // cancelled
        // Check the size before reading, so a huge file isn't loaded into memory.
        if (file.size > AppConstants.maxDocumentBytes) {
          messenger.showSnackBar(tooBig);
          return;
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in file.readStream!) {
          builder.add(chunk);
        }
        name = file.name;
        bytes = builder.takeBytes();
      } on Exception {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              "Couldn't open that photo. Please choose another one.",
            ),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    if (bytes.length > AppConstants.maxDocumentBytes) {
      messenger.showSnackBar(tooBig);
      return;
    }

    setState(() => _isUploading = true);
    widget.onBusyChanged(true);
    try {
      await ref
          .read(riderDocumentsProvider.notifier)
          .upload(widget.type, fileName: name, bytes: bytes);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
        widget.onBusyChanged(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uploaded = widget.uploaded;
    final muted = AppTextStyles.bodySmall.copyWith(
      color: AppColors.textSecondary,
    );
    final action = _isSelfie
        ? (uploaded == null ? 'Take photo' : 'Retake')
        : (uploaded == null ? 'Choose photo' : 'Change');

    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.type.label,
        helperText: uploaded != null
            ? null
            : _isSelfie
            ? 'Taken now with your camera'
            : 'A clear photo of the card from your gallery',
        errorText: uploaded == null && widget.showMissing ? 'Required' : null,
      ),
      child: Row(
        children: [
          Icon(
            uploaded != null
                ? Icons.check_circle
                : _isSelfie
                ? Icons.photo_camera_outlined
                : Icons.photo_library_outlined,
            color: uploaded != null
                ? AppColors.success
                : AppColors.textSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uploaded == null
                      ? 'Not added yet'
                      : uploaded.originalFilename ?? 'Uploaded',
                  style: uploaded == null ? muted : AppTextStyles.bodyMedium,
                  overflow: TextOverflow.ellipsis,
                ),
                if (uploaded != null)
                  Text('Uploaded · ${uploaded.sizeLabel}', style: muted),
              ],
            ),
          ),
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              onPressed: widget.enabled ? _choose : null,
              child: Text(action),
            ),
        ],
      ),
    );
  }
}
