import 'package:equatable/equatable.dart';

/// The `rider_document_type` values the API sends and accepts (#58, #59).
enum RiderDocumentType {
  aadhaar('aadhaar', 'Aadhaar'),
  voterId('voter_id', 'Voter ID'),
  panCard('pan_card', 'PAN card'),
  drivingLicence('driving_licence', 'Driving licence'),
  selfie('selfie', 'Selfie');

  const RiderDocumentType(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

/// `RiderDocument` from docs/api-db/README.md section 2.7: a file that is already uploaded.
class RiderDocumentModel extends Equatable {
  final RiderDocumentType type;
  final String? originalFilename;
  final int fileSizeBytes;

  const RiderDocumentModel({
    required this.type,
    required this.originalFilename,
    required this.fileSizeBytes,
  });

  factory RiderDocumentModel.fromJson(Map<String, dynamic> json) =>
      RiderDocumentModel(
        type: RiderDocumentType.values.firstWhere(
          (t) => t.apiValue == json['document_type'],
        ),
        originalFilename: json['original_filename'] as String?,
        fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      );

  String get sizeLabel => fileSizeBytes < 1024 * 1024
      ? '${(fileSizeBytes / 1024).ceil()} KB'
      : '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  List<Object?> get props => [type, originalFilename, fileSizeBytes];
}
