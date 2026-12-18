import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_document_model.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';

class _LoggedOut extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

/// The first create is saved but its reply is lost, like on a slow connection.
class _SlowNetwork extends RestaurantRemoteDataSource {
  _SlowNetwork() : super(Dio());

  bool saved = false;
  final List<String> uploads = [];

  @override
  Future<RestaurantModel> createRestaurant({
    required String name,
    required String description,
    required String addressLine,
    required String city,
    required double latitude,
    required double longitude,
    required String panNumber,
    required String fssaiNumber,
    required String shopLicenseNumber,
    String? gstNumber,
  }) async {
    if (saved) {
      throw const ServerException('You already have a restaurant.', statusCode: 409, code: 'conflict');
    }
    saved = true;
    throw const TimeoutAppException();
  }

  @override
  Future<List<RestaurantModel>> getMyRestaurants() async => [
        if (saved) RestaurantModel.fromJson(const {'id': 'r-1', 'name': '1-bite', 'approval_status': 'pending'}),
      ];

  @override
  Future<RestaurantDocumentModel> uploadDocument(String restaurantId, DocumentUpload document) async {
    uploads.add('$restaurantId/${document.type.name}');
    return _Uploaded();
  }
}

class _Uploaded extends Fake implements RestaurantDocumentModel {}

class _File extends Fake implements PickedDocument {}

void main() {
  test('retrying after a lost reply uses the saved restaurant and uploads the documents', () async {
    final api = _SlowNetwork();
    final container = ProviderContainer(overrides: [
      authProvider.overrideWith(_LoggedOut.new),
      restaurantRemoteDataSourceProvider.overrideWithValue(api),
    ]);
    addTearDown(container.dispose);
    await container.read(myRestaurantProvider.future);

    Future<void> register() => container.read(myRestaurantProvider.notifier).createRestaurant(
          name: '1-bite',
          description: '',
          addressLine: '12 Beach Rd',
          city: 'Karaikal',
          latitude: 10.9,
          longitude: 79.8,
          panNumber: 'BKRPS4821L',
          fssaiNumber: '12426018000451',
          shopLicenseNumber: 'KKL/2026/201',
          documents: [
            DocumentUpload(type: DocumentType.panCard, documentNumber: 'BKRPS4821L', file: _File()),
          ],
        );

    await expectLater(register(), throwsA(isA<TimeoutAppException>()));
    expect(api.uploads, isEmpty);

    await register();
    expect(api.uploads, ['r-1/panCard']);
    expect(container.read(myRestaurantProvider).value?.id, 'r-1');
  });
}
