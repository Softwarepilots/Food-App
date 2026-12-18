import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/features/delivery_partners/data/datasources/delivery_partner_admin_remote_datasource.dart';
import 'package:garuda_admin/features/delivery_partners/data/models/delivery_partner_admin_model.dart';
import 'package:garuda_admin/features/delivery_partners/data/models/rider_kyc_model.dart';
import 'package:garuda_admin/features/delivery_partners/presentation/providers/delivery_partner_admin_provider.dart';
import 'package:garuda_admin/features/delivery_partners/presentation/widgets/rider_documents_dialog.dart';

const _json = {
  'license_number': 'PY0220210012345',
  'account_number': '123456789012',
  'ifsc_code': 'SBIN0001234',
  'documents': [
    {
      'document_type': 'voter_id',
      'original_filename': 'id.jpg',
      'file_size_bytes': 2048,
      'file_url': 'https://x/f?token=t',
      'download_url': 'https://x/f?token=t&download=a.jpg',
    },
  ],
};

class _FakeApi extends DeliveryPartnerAdminRemoteDataSource {
  _FakeApi(this.kyc) : super(Dio());

  final RiderKycModel kyc;

  @override
  Future<RiderKycModel> getKyc(String partnerId) async => kyc;
}

Future<void> _pump(WidgetTester tester, Map<String, dynamic> json) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deliveryPartnerAdminRemoteDataSourceProvider.overrideWithValue(
          _FakeApi(RiderKycModel.fromJson(json)),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: RiderDocumentsDialog(
            partner: DeliveryPartnerAdminModel.fromJson(const {
              'user_id': 'u-9',
              'full_name': 'Karthik',
              'vehicle_type': 'scooter',
              'vehicle_number': 'PY02AB1234',
            }),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  test('getKyc calls #61', () async {
    RequestOptions? sent;
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent = options;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{'success': true, 'data': _json},
              ),
            );
          },
        ),
      );

    final kyc = await DeliveryPartnerAdminRemoteDataSource(dio).getKyc('u-9');

    expect([sent!.method, sent!.path], ['GET', '/delivery/admin/partners/u-9/documents/']);
    expect(kyc.accountNumber, '123456789012');
    expect(kyc.documents.single.label, 'Voter ID');
  });

  testWidgets('shows the details and each file', (tester) async {
    await _pump(tester, _json);
    for (final text in ['PY0220210012345', '123456789012', 'SBIN0001234', 'Voter ID', 'View', 'Download']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('a rider from before documents were asked for', (tester) async {
    await _pump(tester, {'license_number': 'L1', 'documents': <dynamic>[]});
    expect(find.text('Not given'), findsNWidgets(2));
    expect(find.textContaining("hasn't uploaded"), findsOneWidget);
  });
}
