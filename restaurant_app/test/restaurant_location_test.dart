import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/device_location_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/geocoding_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/models/place_address_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/location_picker_provider.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _FakeLocation implements DeviceLocationDataSource {
  _FakeLocation({this.error});

  final AppException? error;
  int calls = 0;

  @override
  Future<({double latitude, double longitude})> currentPosition() async {
    calls++;
    if (error != null) throw error!;
    return (latitude: 10.912345, longitude: 79.834567);
  }

  @override
  Future<bool> openSettings() async => true;
}

class _FakeGeocoder implements GeocodingRemoteDataSource {
  _FakeGeocoder({this.result = _place});

  final PlaceAddressModel? result;
  final calls = <(double, double)>[];

  @override
  Future<PlaceAddressModel?> reverse({required double latitude, required double longitude}) async {
    calls.add((latitude, longitude));
    return result;
  }
}

const _place = PlaceAddressModel(
  title: 'Bharathiar Road',
  addressLine: '12, Bharathiar Road, Thalatheru',
  city: 'Karaikal',
  subtitle: 'Karaikal, Puducherry 609602',
);

const _restaurant = {
  'id': 'r-1',
  'name': 'Spice Garden',
  'cover_image_url': null,
  'address_line': '12 Beach Rd',
  'city': 'Karaikal',
  'latitude': '10.930000',
  'longitude': '79.850000',
  'average_rating': '0.00',
  'total_reviews': 0,
  'is_active': true,
  'is_accepting_orders': false,
  'approval_status': 'approved',
  'display_status': 'closed',
};

void main() {
  test('Nominatim reply becomes a one-line restaurant address and a city', () {
    final p = PlaceAddressModel.fromNominatim({
      'name': 'Sea Shell Cafe',
      'address': {
        'house_number': '12',
        'road': 'Bharathiar Road',
        'suburb': 'Thalatheru',
        'town': 'Karaikal',
        'state': 'Puducherry',
        'postcode': '609 602',
      },
    });
    expect(p.title, 'Sea Shell Cafe');
    expect(p.addressLine, '12, Bharathiar Road, Thalatheru');
    expect(p.city, 'Karaikal');
    expect(p.subtitle, 'Karaikal, Puducherry 609602');
  });

  test('geocoder asks Nominatim without the Garuda token', () async {
    final adapter = _FakeAdapter(200, {'error': 'Unable to geocode'});
    final ds = GeocodingRemoteDataSource(Dio()..httpClientAdapter = adapter);
    expect(await ds.reverse(latitude: 10.9254321, longitude: 79.838), isNull);
    final req = adapter.requests.single;
    expect(req.uri.host, 'nominatim.openstreetmap.org');
    expect(req.uri.queryParameters['lat'], '10.925432');
    expect(req.headers['Authorization'], isNull);
  });

  test('updateLocation PATCHes #72 with 6-decimal strings and parses the pin', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _restaurant});
    final ds = RestaurantRemoteDataSource(Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter);

    final r = await ds.updateLocation(
      restaurantId: 'r-1',
      addressLine: '12 Beach Rd',
      city: 'Karaikal',
      latitude: 10.93,
      longitude: 79.85,
    );

    final req = adapter.requests.single;
    expect(req.method, 'PATCH');
    expect(req.path, '/restaurants/r-1/location/');
    expect(req.data, {
      'address_line': '12 Beach Rd',
      'city': 'Karaikal',
      'latitude': '10.930000',
      'longitude': '79.850000',
    });
    expect((r.latitude, r.longitude), (10.93, 79.85));
  });

  group('LocationPickerNotifier', () {
    ProviderContainer container(_FakeLocation location, _FakeGeocoder geocoder, PickedLocation? initial) {
      final c = ProviderContainer(overrides: [
        deviceLocationDataSourceProvider.overrideWithValue(location),
        geocodingRemoteDataSourceProvider.overrideWithValue(geocoder),
      ]);
      addTearDown(c.dispose);
      c.listen(locationPickerProvider(initial), (_, _) {});
      return c;
    }

    test('Setup (no saved pin) starts on GPS and looks up the address', () async {
      final location = _FakeLocation();
      final geocoder = _FakeGeocoder();
      final c = container(location, geocoder, null);

      await Future<void>.delayed(Duration.zero);
      final s = c.read(locationPickerProvider(null));
      expect((s.hasPin, s.latitude, s.recenterCount), (true, 10.912345, 1));

      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(c.read(locationPickerProvider(null)).place, _place);
    });

    test('Settings (saved pin) opens there without asking for GPS', () async {
      final location = _FakeLocation();
      const saved = PickedLocation(latitude: 10.93, longitude: 79.85);
      final c = container(location, _FakeGeocoder(), saved);

      await Future<void>.delayed(Duration.zero);
      final s = c.read(locationPickerProvider(saved));
      expect((s.hasPin, s.latitude, s.longitude), (true, 10.93, 79.85));
      expect(location.calls, 0);
    });

    test('a spot OSM cannot name clears the previous address', () async {
      final geocoder = _FakeGeocoder(result: null);
      const saved = PickedLocation(latitude: 10.93, longitude: 79.85, place: _place);
      final c = container(_FakeLocation(), geocoder, saved);

      c.read(locationPickerProvider(saved).notifier).pinMoved(10.5, 80.5);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(geocoder.calls, [(10.5, 80.5)]);
      expect(c.read(locationPickerProvider(saved)).place, isNull);
    });

    test('refused permission leaves no pin and says why', () async {
      final c = container(
        _FakeLocation(error: const ServerException('denied', code: 'location_denied')),
        _FakeGeocoder(),
        null,
      );
      await Future<void>.delayed(Duration.zero);
      final s = c.read(locationPickerProvider(null));
      expect((s.hasPin, s.failure?.code), (false, 'location_denied'));
    });
  });
}
