import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/auth/data/models/user_model.dart';
import 'package:garuda_delivery/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_delivery/features/profile/data/datasources/partner_remote_datasource.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';
import 'package:garuda_delivery/features/profile/data/models/rider_document_model.dart';
import 'package:garuda_delivery/features/profile/presentation/providers/partner_provider.dart';
import 'package:garuda_delivery/features/profile/presentation/providers/rider_documents_provider.dart';
import 'package:garuda_delivery/features/profile/presentation/screens/partner_setup_screen.dart';
import 'package:garuda_delivery/features/profile/presentation/widgets/document_upload_tile.dart';

class _LoggedIn extends AuthNotifier {
  @override
  AuthState build() => AuthState.authenticated(
    UserModel.fromJson(const {'id': 'u-1', 'full_name': 'Karthik'}),
  );
}

final _profile = PartnerProfileModel.fromJson(const {
  'user_id': 'u-1',
  'vehicle_type': 'motorcycle',
  'vehicle_number': 'PY02AB1234',
  'license_number': 'L1',
});

RiderDocumentModel _doc(RiderDocumentType type) => RiderDocumentModel(
  type: type,
  originalFilename: '${type.apiValue}.jpg',
  fileSizeBytes: 2048,
);

class _FakeApi extends PartnerRemoteDataSource {
  _FakeApi(this.documents, {this.replyLost = false}) : super(Dio());

  List<RiderDocumentModel> documents;

  /// The profile was saved by an earlier attempt whose reply timed out.
  final bool replyLost;
  final List<String> calls = [];

  @override
  Future<PartnerProfileModel?> getProfile() async =>
      calls.contains('profile') && replyLost ? _profile : null;

  @override
  Future<List<RiderDocumentModel>> getDocuments() async => documents;

  @override
  Future<RiderDocumentModel> uploadDocument({
    required RiderDocumentType type,
    required String fileName,
    required Uint8List bytes,
  }) async {
    calls.add('upload ${type.apiValue}');
    return _doc(type);
  }

  @override
  Future<void> saveBankAccount({
    required String accountNumber,
    required String ifscCode,
  }) async => calls.add('bank $accountNumber $ifscCode');

  @override
  Future<PartnerProfileModel> createProfile({
    required String vehicleType,
    required String vehicleNumber,
    required String licenseNumber,
  }) async {
    calls.add('profile');
    if (replyLost) {
      throw const ServerException('Already there.', code: 'conflict');
    }
    return _profile;
  }
}

const _all = [
  RiderDocumentType.voterId,
  RiderDocumentType.panCard,
  RiderDocumentType.drivingLicence,
  RiderDocumentType.selfie,
];

Future<ProviderContainer> _pump(WidgetTester tester, _FakeApi api) async {
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      authProvider.overrideWith(_LoggedIn.new),
      partnerRemoteDataSourceProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: PartnerSetupScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> _fill(WidgetTester tester, {String again = '123456789012'}) async {
  Future<void> type(String label, String text) =>
      tester.enterText(find.widgetWithText(TextFormField, label), text);
  await type('Vehicle number', 'PY02AB1234');
  await type('License number', 'L1');
  await type('Bank account number', '123456789012');
  await type('Confirm bank account number', again);
  await type('IFSC code', 'sbin0001234');
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.text('Submit for verification'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('nothing is sent while documents are missing', (tester) async {
    final api = _FakeApi([_doc(RiderDocumentType.panCard)]);
    await _pump(tester, api);
    await _fill(tester);
    await _submit(tester);

    expect(api.calls, isEmpty);
    // Aadhaar (the default identity proof), driving licence and selfie.
    expect(find.text('Required'), findsNWidgets(3));
  });

  testWidgets('a mistyped account number is caught', (tester) async {
    final api = _FakeApi([for (final t in _all) _doc(t)]);
    await _pump(tester, api);
    await _fill(tester, again: '123456789013');
    await _submit(tester);

    expect(api.calls, isEmpty);
    expect(find.text("The account numbers don't match"), findsOneWidget);
  });

  testWidgets('saves the bank account, then the profile', (tester) async {
    final api = _FakeApi([for (final t in _all) _doc(t)]);
    final container = await _pump(tester, api);
    // An uploaded Voter ID is shown without choosing it again.
    expect(find.text('voter_id.jpg'), findsOneWidget);
    await _fill(tester);
    await _submit(tester);

    expect(api.calls, ['bank 123456789012 SBIN0001234', 'profile']);
    expect(container.read(myPartnerProfileProvider).value?.fullName, 'Karthik');
  });

  testWidgets('a lost reply does not trap the rider on Setup', (tester) async {
    final api = _FakeApi([for (final t in _all) _doc(t)], replyLost: true);
    final container = await _pump(tester, api);
    await _fill(tester);
    await _submit(tester);

    expect(container.read(myPartnerProfileProvider).value, isNotNull);
  });

  Finder takePhoto(RiderDocumentType type) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is DocumentUploadTile && w.type == type,
    ),
    matching: find.text('Take photo'),
  );

  void noCamera(WidgetTester tester) {
    // A device without a camera.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/camera'),
      (call) async => call.method == 'availableCameras' ? <dynamic>[] : null,
    );
  }

  testWidgets('the selfie opens the camera, not the gallery', (tester) async {
    noCamera(tester);
    await _pump(tester, _FakeApi([]));
    await tester.ensureVisible(takePhoto(RiderDocumentType.selfie));
    await tester.tap(takePhoto(RiderDocumentType.selfie));
    await tester.pumpAndSettle();

    expect(find.text('Take a selfie'), findsOneWidget);
    expect(find.text('No camera was found on this device.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    // Debug builds (tests, the simulator) can stand in a drawn photo for the camera.
    await tester.runAsync(() async {
      await tester.tap(find.text('Use a test photo (debug only)'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('Use photo'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
  });

  testWidgets(
    'ID cards are chosen from the gallery, only the selfie uses the camera',
    (tester) async {
      await _pump(tester, _FakeApi([]));
      void expectAction(RiderDocumentType type, String action) {
        final button = find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is DocumentUploadTile && w.type == type,
          ),
          matching: find.text(action),
        );
        expect(button, findsOneWidget);
      }

      expectAction(RiderDocumentType.aadhaar, 'Choose photo');
      expectAction(RiderDocumentType.panCard, 'Choose photo');
      expectAction(RiderDocumentType.drivingLicence, 'Choose photo');
      expectAction(RiderDocumentType.selfie, 'Take photo');
    },
  );

  test('an upload replaces that type in the list', () async {
    final api = _FakeApi([_doc(RiderDocumentType.panCard)]);
    final container = ProviderContainer(
      overrides: [partnerRemoteDataSourceProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    container.listen(riderDocumentsProvider, (_, _) {});
    await container.read(riderDocumentsProvider.future);
    final notifier = container.read(riderDocumentsProvider.notifier);

    for (final type in [RiderDocumentType.panCard, RiderDocumentType.selfie]) {
      await notifier.upload(type, fileName: 'a.jpg', bytes: Uint8List(3));
    }

    final types = container
        .read(riderDocumentsProvider)
        .value!
        .map((d) => d.type);
    expect(types, [RiderDocumentType.panCard, RiderDocumentType.selfie]);
  });

  test('#59 is multipart and #60 sends the account', () async {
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
                data: <String, dynamic>{
                  'success': true,
                  'data': {'document_type': 'selfie', 'file_size_bytes': 3},
                },
              ),
            );
          },
        ),
      );
    final api = PartnerRemoteDataSource(dio);

    final doc = await api.uploadDocument(
      type: RiderDocumentType.selfie,
      fileName: 'selfie.jpg',
      bytes: Uint8List(3),
    );
    await api.saveBankAccount(
      accountNumber: '123456789',
      ifscCode: 'SBIN0001234',
    );

    expect(doc.type, RiderDocumentType.selfie);
    expect(
      [sent[0].method, sent[0].path],
      ['POST', '/delivery/partners/me/documents/'],
    );
    final form = sent[0].data as FormData;
    expect(form.fields.single.value, 'selfie');
    expect(form.files.single.value.filename, 'selfie.jpg');
    expect(
      [sent[1].method, sent[1].path],
      ['PUT', '/delivery/partners/me/bank-account/'],
    );
    expect(sent[1].data, {
      'account_number': '123456789',
      'ifsc_code': 'SBIN0001234',
    });
  });
}
