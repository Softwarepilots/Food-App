import 'package:equatable/equatable.dart';

/// `RiderKyc` from docs/api-db/README.md section 2.7 (#61): what an admin checks before verifying.
class RiderKycModel extends Equatable {
  final String licenseNumber;

  /// Null for riders who finished Setup before bank accounts were asked for.
  final String? accountNumber;
  final String? ifscCode;
  final List<RiderKycDocumentModel> documents;

  const RiderKycModel({
    required this.licenseNumber,
    required this.accountNumber,
    required this.ifscCode,
    required this.documents,
  });

  factory RiderKycModel.fromJson(Map<String, dynamic> json) => RiderKycModel(
    licenseNumber: json['license_number'] as String? ?? '',
    accountNumber: json['account_number'] as String?,
    ifscCode: json['ifsc_code'] as String?,
    documents: (json['documents'] as List<dynamic>? ?? [])
        .map((d) => RiderKycDocumentModel.fromJson(d as Map<String, dynamic>))
        .toList(),
  );

  @override
  List<Object?> get props => [licenseNumber, accountNumber, ifscCode, documents];
}

/// One file. The links expire after a few minutes: never store them.
class RiderKycDocumentModel extends Equatable {
  final String documentType;
  final String? originalFilename;
  final int fileSizeBytes;
  final String? fileUrl;
  final String? downloadUrl;

  const RiderKycDocumentModel({
    required this.documentType,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.fileUrl,
    required this.downloadUrl,
  });

  factory RiderKycDocumentModel.fromJson(Map<String, dynamic> json) =>
      RiderKycDocumentModel(
        documentType: json['document_type'] as String? ?? '',
        originalFilename: json['original_filename'] as String?,
        fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
        fileUrl: json['file_url'] as String?,
        downloadUrl: json['download_url'] as String?,
      );

  String get label => switch (documentType) {
    'aadhaar' => 'Aadhaar',
    'voter_id' => 'Voter ID',
    'pan_card' => 'PAN card',
    'driving_licence' => 'Driving licence',
    'selfie' => 'Selfie',
    _ => documentType,
  };

  String get sizeLabel => fileSizeBytes < 1024 * 1024
      ? '${(fileSizeBytes / 1024).ceil()} KB'
      : '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  List<Object?> get props => [documentType, originalFilename, fileSizeBytes, fileUrl, downloadUrl];
}
