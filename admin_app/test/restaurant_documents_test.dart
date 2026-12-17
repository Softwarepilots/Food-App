import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/restaurants/data/datasources/restaurant_admin_remote_datasource.dart';
import 'package:garuda_admin/features/restaurants/data/models/restaurant_admin_model.dart';
import 'package:garuda_admin/features/restaurants/data/models/restaurant_document_model.dart';
import 'package:garuda_admin/features/restaurants/presentation/providers/restaurant_admin_provider.dart';
import 'package:garuda_admin/features/restaurants/presentation/widgets/restaurant_documents_dialog.dart';

const _json = {
  'id': 'd-1',
  'document_type': 'fssai_license',
  'document_number': '12426018000728',
  'original_filename': 'img.jpeg',
  'content_type': 'image/jpeg',
  'file_size_bytes': 35860,
  'expiry_date': '2027-12-24',
  'verification_status': 'pending',
  'updated_at': '2026-12-16T05:08:03.231088Z',
  'file_url': 'https://x.supabase.co/f?token=t',
  'download_url': 'https://x.supabase.co/f?token=t&download=a.jpg',
};

class _FakeApi extends RestaurantAdminRemoteDataSource {
  _FakeApi(this.answer) : super(Dio());

  final Future<List<RestaurantDocumentModel>> Function() answer;
  final List<String> asked = [];
  final List<String> decisions = [];
  Object? failWith;

  Future<RestaurantDocumentModel> _answer(String status, String? reason) async {
    decisions.add(reason == null ? status : '$status: $reason');
    if (failWith case final error?) throw error;
    return RestaurantDocumentModel.fromJson({
      ..._json,
      'verification_status': status,
      'rejection_reason': reason,
      'updated_at': 'v2',
    });
  }

  @override
  Future<RestaurantDocumentModel> approveDocument(
    String restaurantId,
    RestaurantDocumentModel document,
  ) => _answer('approved', null);

  @override
  Future<RestaurantDocumentModel> rejectDocument(
    String restaurantId,
    RestaurantDocumentModel document,
    String reason,
  ) => _answer('rejected', reason);

  @override
  Future<List<RestaurantDocumentModel>> getDocuments(String restaurantId) {
    asked.add(restaurantId);
    return answer();
  }
}

Future<_FakeApi> _pump(
  WidgetTester tester,
  Future<List<RestaurantDocumentModel>> Function() answer,
) async {
  final api = _FakeApi(answer);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        restaurantAdminRemoteDataSourceProvider.overrideWithValue(api),
      ],
      child: MaterialApp(
        // The test font is far wider than Poppins and would overflow ErrorView's button.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(0.6)),
          child: child!,
        ),
        home: Scaffold(
          body: RestaurantDocumentsDialog(
            restaurant: RestaurantAdminModel.fromJson(const {
              'id': 'r-9',
              'name': 'bite2',
              'approval_status': 'pending',
            }),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return api;
}

void main() {
  test('getDocuments calls #55', () async {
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
                data: <String, dynamic>{
                  'success': true,
                  'data': [_json],
                },
              ),
            );
          },
        ),
      );

    final docs = await RestaurantAdminRemoteDataSource(dio).getDocuments('r-9');

    expect(sent!.method, 'GET');
    expect(sent!.path, '/restaurants/admin/r-9/documents/');
    expect(docs.single.label, 'FSSAI licence');
    expect(docs.single.sizeLabel, '36 KB');
    expect(docs.single.downloadUrl, contains('download='));
  });

  testWidgets('shows each document with View and Download', (tester) async {
    final api = await _pump(
      tester,
      () async => [RestaurantDocumentModel.fromJson(_json)],
    );

    expect(api.asked, ['r-9']);
    expect(find.text('FSSAI licence'), findsOneWidget);
    expect(find.text('12426018000728'), findsOneWidget);
    expect(find.text('Valid until 24 Dec 2027'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);

    // Links are renewed before they expire while the dialog stays open.
    await tester.pump(const Duration(minutes: 4));
    await tester.pump();
    expect(api.asked, ['r-9', 'r-9']);
  });

  testWidgets('no links: says so instead of offering dead buttons', (
    tester,
  ) async {
    await _pump(
      tester,
      () async => [
        RestaurantDocumentModel.fromJson({
          ..._json,
          'file_url': null,
          'download_url': null,
        }),
      ],
    );
    expect(find.text('Download'), findsNothing);
    expect(find.textContaining("isn't available"), findsOneWidget);
  });

  testWidgets('empty and error states', (tester) async {
    await _pump(tester, () async => []);
    expect(find.text('No documents'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, () async => throw const NetworkException());
    expect(find.textContaining('No internet connection'), findsOneWidget);
  });

  test('#56 and #57 send back the exact updated_at', () async {
    final sent = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent.add(options);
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
    final api = RestaurantAdminRemoteDataSource(dio);
    final doc = RestaurantDocumentModel.fromJson(_json);

    await api.approveDocument('r-9', doc);
    await api.rejectDocument('r-9', doc, ' Blurry ');

    expect(sent[0].path, '/restaurants/admin/r-9/documents/d-1/approve/');
    expect(sent[0].data, {'updated_at': '2026-12-16T05:08:03.231088Z'});
    expect(sent[1].path, '/restaurants/admin/r-9/documents/d-1/reject/');
    expect(sent[1].data, {
      'updated_at': '2026-12-16T05:08:03.231088Z',
      'reason': 'Blurry',
    });
  });

  testWidgets('approve, then change it to rejected with a reason', (
    tester,
  ) async {
    final api = await _pump(
      tester,
      () async => [RestaurantDocumentModel.fromJson(_json)],
    );

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('approved'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Reject');
    await tester.tap(confirm); // no reason yet
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason'), findsOneWidget);
    expect(api.decisions, ['approved']);

    await tester.enterText(find.byType(TextFormField), 'Blurry photo');
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(api.decisions, ['approved', 'rejected: Blurry photo']);
    expect(find.text('rejected'), findsOneWidget);
    expect(find.text('Reason: Blurry photo'), findsOneWidget);
  });

  testWidgets('a refused decision shows why and reloads', (tester) async {
    final api = await _pump(
      tester,
      () async => [RestaurantDocumentModel.fromJson(_json)],
    );
    api.failWith = const ServerException(
      'This document changed since you opened it.',
      code: 'conflict',
    );

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    expect(find.textContaining('changed since you opened it'), findsOneWidget);
    expect(find.text('pending'), findsOneWidget);
    expect(api.asked, hasLength(2));
  });
}
