import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_document_model.dart';

/// Answers every request with one canned response and records what was sent (body included).
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];
  final List<String> sentBodies = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    if (requestStream != null) {
      final bytes = await requestStream.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      sentBodies.add(latin1.decode(bytes));
    }
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

RestaurantRemoteDataSource _datasource(_FakeAdapter adapter) =>
    RestaurantRemoteDataSource(Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter);

const _document = {
  'id': 'd-1',
  'document_type': 'fssai_license',
  'document_number': '12345678901234',
  'original_filename': 'fssai.pdf',
  'content_type': 'application/pdf',
  'file_size_bytes': 9,
  'expiry_date': '2027-03-31',
  'verification_status': 'pending',
  'rejection_reason': null,
  'reviewed_at': null,
  'created_at': '2026-12-15T10:00:00Z',
  'updated_at': '2026-12-15T10:00:00Z',
  'file_url': 'https://x.supabase.co/storage/v1/object/sign/documents/a?token=t',
};

void main() {
  final pdf = PickedDocument(fileName: 'fssai.pdf', bytes: Uint8List.fromList(utf8.encode('%PDF-1.7\n')));

  test('#54 uploadDocument posts multipart with type, number, expiry and file', () async {
    final adapter = _FakeAdapter(201, {'success': true, 'data': _document});
    final doc = await _datasource(adapter).uploadDocument(
      'r-1',
      DocumentUpload(
        type: DocumentType.fssaiLicense,
        documentNumber: ' 12345678901234 ',
        file: pdf,
        expiryDate: DateTime(2027, 3, 31),
      ),
    );

    final req = adapter.requests.single;
    expect(req.method, 'POST');
    expect(req.path, '/restaurants/r-1/documents/');
    expect(req.headers[Headers.contentTypeHeader], startsWith('multipart/form-data'));
    final body = adapter.sentBodies.single;
    expect(body, contains('name="document_type"\r\n\r\nfssai_license'));
    expect(body, contains('name="document_number"\r\n\r\n12345678901234'));
    expect(body, contains('name="expiry_date"\r\n\r\n2027-03-31'));
    expect(body, contains('filename="fssai.pdf"'));
    expect(body, contains('%PDF-1.7'));

    expect(doc.type, DocumentType.fssaiLicense);
    expect(doc.verificationStatus, 'pending');
    expect(doc.expiryDate, DateTime(2027, 3, 31));
  });

  test('#54 PAN upload sends no expiry date', () async {
    final adapter = _FakeAdapter(201, {
      'success': true,
      'data': {..._document, 'document_type': 'pan_card', 'document_number': 'ABCDE1234F', 'expiry_date': null},
    });
    await _datasource(adapter).uploadDocument(
      'r-1',
      DocumentUpload(type: DocumentType.panCard, documentNumber: 'abcde1234f', file: pdf),
    );
    final body = adapter.sentBodies.single;
    expect(body, isNot(contains('expiry_date')));
    expect(body, contains('name="document_number"\r\n\r\nABCDE1234F'));
  });

  test('#54 field errors become a ValidationException', () async {
    final adapter = _FakeAdapter(400, {
      'success': false,
      'error': {
        'code': 'validation_error',
        'message': 'Upload a PDF, JPG or PNG file.',
        'details': {'file': ['Upload a PDF, JPG or PNG file.']},
      },
    });
    await expectLater(
      _datasource(adapter).uploadDocument(
        'r-1',
        DocumentUpload(type: DocumentType.panCard, documentNumber: 'ABCDE1234F', file: pdf),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('#53 getDocuments parses the list', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_document],
    });
    final docs = await _datasource(adapter).getDocuments('r-1');
    expect(adapter.requests.single.path, '/restaurants/r-1/documents/');
    expect(docs.single.fileUrl, contains('/object/sign/'));
  });
}
