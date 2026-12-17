import 'package:equatable/equatable.dart';

/// `RestaurantDocument` from docs/api-db/README.md section 2.6, as the admin sees it (#55).
/// [fileUrl] and [downloadUrl] are signed links that expire after a few minutes: never store them.
/// Both are null when Storage couldn't sign them.
class RestaurantDocumentModel extends Equatable {
  final String id;
  final String documentType;
  final String documentNumber;
  final String? originalFilename;
  final int fileSizeBytes;
  final DateTime? expiryDate;

  /// `pending`, `approved` or `rejected`.
  final String verificationStatus;
  final String? rejectionReason;

  /// Sent back with a decision (#56/#57) so the server can tell whether the file was replaced
  /// meanwhile. Kept as text: a web DateTime would drop the microseconds and never match.
  final String updatedAt;
  final String? fileUrl;
  final String? downloadUrl;

  const RestaurantDocumentModel({
    required this.id,
    required this.documentType,
    required this.documentNumber,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.expiryDate,
    required this.verificationStatus,
    required this.rejectionReason,
    required this.updatedAt,
    required this.fileUrl,
    required this.downloadUrl,
  });

  factory RestaurantDocumentModel.fromJson(Map<String, dynamic> json) =>
      RestaurantDocumentModel(
        id: json['id'] as String,
        documentType: json['document_type'] as String? ?? '',
        documentNumber: json['document_number'] as String? ?? '',
        originalFilename: json['original_filename'] as String?,
        fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
        expiryDate: DateTime.tryParse(json['expiry_date'] as String? ?? ''),
        verificationStatus: json['verification_status'] as String? ?? 'pending',
        rejectionReason: json['rejection_reason'] as String?,
        updatedAt: json['updated_at'] as String? ?? '',
        fileUrl: json['file_url'] as String?,
        downloadUrl: json['download_url'] as String?,
      );

  String get label => switch (documentType) {
    'fssai_license' => 'FSSAI licence',
    'pan_card' => 'PAN card',
    'gstin_certificate' => 'GSTIN certificate',
    _ => documentType,
  };

  String get sizeLabel => fileSizeBytes < 1024 * 1024
      ? '${(fileSizeBytes / 1024).ceil()} KB'
      : '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  List<Object?> get props => [
    id,
    documentType,
    documentNumber,
    originalFilename,
    fileSizeBytes,
    expiryDate,
    verificationStatus,
    rejectionReason,
    updatedAt,
    fileUrl,
    downloadUrl,
  ];
}
