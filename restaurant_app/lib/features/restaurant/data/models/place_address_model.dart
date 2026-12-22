import 'package:equatable/equatable.dart';

/// Address text for a map point, from OpenStreetMap Nominatim's reverse lookup. Only used to
/// pre-fill the restaurant's Address and City: both stay editable, and the API stores what
/// the owner saves.
class PlaceAddressModel extends Equatable {
  /// Short heading for the picker's card, e.g. the shop's name on OSM or the road.
  final String title;

  /// Door number, road and locality: "12, Bharathiar Road, Thalatheru".
  final String addressLine;
  final String city;

  /// "Karaikal, Puducherry 609602", under the title.
  final String subtitle;

  const PlaceAddressModel({
    required this.title,
    required this.addressLine,
    required this.city,
    required this.subtitle,
  });

  /// Parses Nominatim's `format=jsonv2` reply. Indian addresses rarely have every part, so
  /// each field falls back through the nearest coarser OSM key.
  factory PlaceAddressModel.fromNominatim(Map<String, dynamic> json) {
    final a = (json['address'] as Map<String, dynamic>?) ?? const {};
    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = (a[k] as String?)?.trim();
        if (v != null && v.isNotEmpty) return v;
      }
      return null;
    }

    final house = pick(['house_number']);
    final road = pick(['road', 'pedestrian', 'footway', 'residential']);
    final locality = pick(['neighbourhood', 'suburb', 'quarter', 'hamlet']);
    final city = pick(['city', 'town', 'village', 'municipality', 'county', 'state_district']) ?? '';
    final state = pick(['state']) ?? '';
    final digits = ((a['postcode'] as String?) ?? '').replaceAll(RegExp(r'\D'), '');
    final pin = digits.length == 6 ? digits : '';
    final name = (json['name'] as String?)?.trim();

    return PlaceAddressModel(
      title: (name?.isNotEmpty ?? false) ? name! : (road ?? locality ?? city),
      addressLine: [house, road, locality].whereType<String>().join(', '),
      city: city,
      subtitle: [city, [state, pin].where((s) => s.isNotEmpty).join(' ')].where((s) => s.isNotEmpty).join(', '),
    );
  }

  @override
  List<Object?> get props => [title, addressLine, city, subtitle];
}

/// What the location picker hands back: the pin, plus the looked-up address when there is one.
class PickedLocation extends Equatable {
  final double latitude;
  final double longitude;
  final PlaceAddressModel? place;

  const PickedLocation({required this.latitude, required this.longitude, this.place});

  @override
  List<Object?> get props => [latitude, longitude, place];
}
