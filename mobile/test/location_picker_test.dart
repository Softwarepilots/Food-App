import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/checkout/data/datasources/device_location_datasource.dart';
import 'package:foodapp_customer/features/checkout/data/datasources/geocoding_remote_datasource.dart';
import 'package:foodapp_customer/features/checkout/data/models/address_model.dart';
import 'package:foodapp_customer/features/checkout/data/models/place_address_model.dart';
import 'package:foodapp_customer/features/checkout/presentation/providers/location_picker_provider.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeLocation implements DeviceLocationDataSource {
  _FakeLocation({this.error});

  final AppException? error;

  @override
  Future<({double latitude, double longitude})> currentPosition() async {
    if (error != null) throw error!;
    return (latitude: 10.912345678, longitude: 79.834567891);
  }

  @override
  Future<({double latitude, double longitude})?> lastKnownPosition() async =>
      null;

  @override
  Future<bool> openSettings() async => true;
}

class _FakeGeocoder implements GeocodingRemoteDataSource {
  final calls = <(double, double)>[];

  @override
  Future<PlaceAddressModel?> reverse({
    required double latitude,
    required double longitude,
  }) async {
    calls.add((latitude, longitude));
    return const PlaceAddressModel(
      title: 'Bharathiar Road',
      area: 'Bharathiar Road',
      city: 'Karaikal',
      state: 'Puducherry',
      pincode: '609602',
    );
  }
}

const _karaikal = {
  'name': '',
  'address': {
    'house_number': '12',
    'road': 'Bharathiar Road',
    'suburb': 'Thalatheru',
    'town': 'Karaikal',
    'state': 'Puducherry',
    'postcode': '609 602',
  },
};

void main() {
  group('PlaceAddressModel.fromNominatim', () {
    test('splits OSM parts into house number, area and city', () {
      final p = PlaceAddressModel.fromNominatim(_karaikal);
      expect(p.title, 'Bharathiar Road');
      expect(p.houseNumber, '12');
      expect(p.area, 'Bharathiar Road, Thalatheru');
      expect(p.city, 'Karaikal');
      expect(p.state, 'Puducherry');
      expect(p.pincode, '609602');
      expect(p.subtitle, 'Karaikal, Puducherry 609602');
    });

    test(
      'falls back to the locality when there is no road, and drops odd PINs',
      () {
        final p = PlaceAddressModel.fromNominatim({
          'address': {
            'neighbourhood': 'Kovilpathu',
            'village': 'Kottucherry',
            'state': 'Puducherry',
            'postcode': '6096',
          },
        });
        expect(p.title, 'Kovilpathu');
        expect(p.houseNumber, isNull);
        expect(p.area, 'Kovilpathu');
        expect(p.city, 'Kottucherry');
        expect(p.pincode, '');
        expect(p.subtitle, 'Kottucherry, Puducherry');
      },
    );
  });

  group('AddressModel.composeLines', () {
    test('house + building on line 1, area + landmark on line 2', () {
      final l = AddressModel.composeLines(
        house: ' 4B, 2nd floor ',
        building: 'Sea View Apartments',
        area: 'Bharathiar Road, Thalatheru',
        landmark: 'Opposite the bus stand',
      );
      expect(l.line1, '4B, 2nd floor, Sea View Apartments');
      expect(
        l.line2,
        'Bharathiar Road, Thalatheru, Landmark: Opposite the bus stand',
      );
    });

    test('skips empty optional parts', () {
      final l = AddressModel.composeLines(
        house: '12',
        area: 'Beach Road',
        landmark: 'near the lighthouse',
      );
      expect(l.line1, '12');
      expect(l.line2, 'Beach Road, Landmark: near the lighthouse');
      expect(AddressModel.composeLines(house: '12', area: ' ').line2, isNull);
    });
  });

  group('GeocodingRemoteDataSource.reverse', () {
    test(
      'asks Nominatim with 6-decimal coordinates and parses the reply',
      () async {
        final adapter = _FakeAdapter(200, _karaikal);
        final ds = GeocodingRemoteDataSource(
          Dio()..httpClientAdapter = adapter,
        );

        final p = await ds.reverse(latitude: 10.9254321, longitude: 79.838);

        final q = adapter.requests.single.uri.queryParameters;
        expect(adapter.requests.single.uri.host, 'nominatim.openstreetmap.org');
        expect(q['lat'], '10.925432');
        expect(q['lon'], '79.838000');
        expect(q['format'], 'jsonv2');
        expect(p?.city, 'Karaikal');
        // The Garuda token must never reach a third party.
        expect(adapter.requests.single.headers['Authorization'], isNull);
      },
    );

    test('returns null where OSM has no address', () async {
      final ds = GeocodingRemoteDataSource(
        Dio()
          ..httpClientAdapter = _FakeAdapter(200, {
            'error': 'Unable to geocode',
          }),
      );
      expect(await ds.reverse(latitude: 10, longitude: 80), isNull);
    });

    test('#122 (Google via the Garuda API) comes first', () async {
      final osm = _FakeAdapter(200, _karaikal);
      final api = _FakeAdapter(200, {
        'success': true,
        'data': {
          'title': 'Keezhakasakudy',
          'house_number': null,
          'area': 'Kovil Street, Keezhakasakudy',
          'city': 'Karaikal',
          'state': 'Puducherry',
          'pincode': '609604',
        },
      });
      final ds = GeocodingRemoteDataSource(
        Dio()..httpClientAdapter = osm,
        api: Dio(BaseOptions(baseUrl: 'https://api.test/api/v1'))..httpClientAdapter = api,
      );

      final p = await ds.reverse(latitude: 10.9, longitude: 79.8);

      expect(p?.title, 'Keezhakasakudy');
      expect(p?.pincode, '609604');
      expect(api.requests.single.uri.path, '/api/v1/auth/addresses/geocode/');
      expect(osm.requests, isEmpty);
    });

    test('falls back to OpenStreetMap when #122 is not set up', () async {
      final osm = _FakeAdapter(200, _karaikal);
      final ds = GeocodingRemoteDataSource(
        Dio()..httpClientAdapter = osm,
        api: Dio()
          ..httpClientAdapter = _FakeAdapter(503, {
            'success': false,
            'error': {'code': 'not_configured', 'message': 'x', 'details': {}},
          }),
      );

      final p = await ds.reverse(latitude: 10.9, longitude: 79.8);

      expect(p?.city, 'Karaikal');
      expect(osm.requests, hasLength(1));
    });

    test('maps HTTP failures to AppExceptions', () async {
      final ds = GeocodingRemoteDataSource(
        Dio()..httpClientAdapter = _FakeAdapter(429, {}),
      );
      expect(
        ds.reverse(latitude: 10, longitude: 80),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('LocationPickerNotifier', () {
    ProviderContainer container({
      AppException? locationError,
      _FakeGeocoder? geocoder,
    }) {
      final c = ProviderContainer(
        overrides: [
          deviceLocationDataSourceProvider.overrideWithValue(
            _FakeLocation(error: locationError),
          ),
          geocodingRemoteDataSourceProvider.overrideWithValue(
            geocoder ?? _FakeGeocoder(),
          ),
        ],
      );
      addTearDown(c.dispose);
      // Keep the auto-dispose provider alive for the whole test.
      c.listen(locationPickerProvider, (_, _) {});
      return c;
    }

    test(
      'starts on the GPS fix, recentres the map and looks up the address',
      () async {
        final geocoder = _FakeGeocoder();
        final c = container(geocoder: geocoder);

        await Future<void>.delayed(Duration.zero);
        final s = c.read(locationPickerProvider);
        expect(s.hasPin, isTrue);
        expect(s.latitude, closeTo(10.912345678, 1e-9));
        expect(s.recenterCount, 1);

        // The lookup waits for the pin to settle (Nominatim allows 1 request a second).
        await Future<void>.delayed(const Duration(milliseconds: 1300));
        expect(geocoder.calls, hasLength(1));
        expect(c.read(locationPickerProvider).place?.pincode, '609602');
      },
    );

    test(
      'a refused permission leaves the default centre without a pin',
      () async {
        final c = container(
          locationError: const ServerException(
            'denied',
            code: 'location_denied',
          ),
        );

        await Future<void>.delayed(Duration.zero);
        final s = c.read(locationPickerProvider);
        expect(s.hasPin, isFalse);
        expect(s.failure?.code, 'location_denied');
      },
    );

    test(
      'dragging moves the pin and only the settled point is looked up',
      () async {
        final geocoder = _FakeGeocoder();
        final c = container(
          locationError: const ServerException(
            'off',
            code: 'location_disabled',
          ),
          geocoder: geocoder,
        );
        await Future<void>.delayed(Duration.zero);

        final n = c.read(locationPickerProvider.notifier);
        n.pinMoved(10.93, 79.84);
        n.pinMoved(10.94, 79.85);
        expect(c.read(locationPickerProvider).hasPin, isTrue);

        await Future<void>.delayed(const Duration(milliseconds: 1300));
        expect(geocoder.calls, [(10.94, 79.85)]);
      },
    );
  });
}
