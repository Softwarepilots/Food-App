import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// The `restaurant_document_type` values the API sends and accepts (#53, #54).
enum DocumentType {
  fssaiLicense('fssai_license', 'FSSAI licence'),
  panCard('pan_card', 'PAN card'),
  gstinCertificate('gstin_certificate', 'GSTIN certificate');

  const DocumentType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DocumentType fromApi(String value) => values.firstWhere((t) => t.apiValue == value);
}

/// A file the owner picked on the Setup screen and hasn't uploaded yet.
class PickedDocument extends Equatable {
  final String fileName;
  final Uint8List bytes;

  const PickedDocument({required this.fileName, required this.bytes});

  int get sizeBytes => bytes.length;

  /// Two picks are equal only if they're the same pick (same bytes object): re-picking a file,
  /// even the same one, counts as a new upload. Avoids comparing megabytes byte by byte.
  @override
  List<Object?> get props => [fileName, bytes.length, identityHashCode(bytes)];
}

/// One #54 upload: the document's number (the same one entered on the form), the file and,
/// for FSSAI only, the licence's expiry date.
class DocumentUpload extends Equatable {
  final DocumentType type;
  final String documentNumber;
  final PickedDocument file;
  final DateTime? expiryDate;

  const DocumentUpload({required this.type, required this.documentNumber, required this.file, this.expiryDate});

  @override
  List<Object?> get props => [type, documentNumber, file, expiryDate];
}

/// `RestaurantDocument` from docs/api-db/README.md section 2.6.
/// [fileUrl] is a signed link that expires after a few minutes: open it right away, never store it.
class RestaurantDocumentModel extends Equatable {
  final String id;
  final DocumentType type;
  final String documentNumber;
  final String? originalFilename;
  final String contentType;
  final int fileSizeBytes;
  final DateTime? expiryDate;

  /// `pending`, `approved` or `rejected` (admin review). A re-upload goes back to `pending`.
  final String verificationStatus;
  final String? rejectionReason;
  final String? fileUrl;

  const RestaurantDocumentModel({
    required this.id,
    required this.type,
    required this.documentNumber,
    required this.originalFilename,
    required this.contentType,
    required this.fileSizeBytes,
    required this.expiryDate,
    required this.verificationStatus,
    required this.rejectionReason,
    required this.fileUrl,
  });

  factory RestaurantDocumentModel.fromJson(Map<String, dynamic> json) {
    final expiry = json['expiry_date'] as String?;
    return RestaurantDocumentModel(
      id: json['id'] as String,
      type: DocumentType.fromApi(json['document_type'] as String),
      documentNumber: json['document_number'] as String,
      originalFilename: json['original_filename'] as String?,
      contentType: json['content_type'] as String,
      fileSizeBytes: (json['file_size_bytes'] as num).toInt(),
      expiryDate: expiry == null ? null : DateTime.parse(expiry),
      verificationStatus: json['verification_status'] as String,
      rejectionReason: json['rejection_reason'] as String?,
      fileUrl: json['file_url'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, type, documentNumber, fileSizeBytes, expiryDate, verificationStatus, rejectionReason];
}
