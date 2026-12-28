import 'package:equatable/equatable.dart';

/// Address text for a map point, from the Garuda API (#122, Google) or OpenStreetMap
/// Nominatim's reverse lookup. Only
/// used to show the pin's area and pre-fill the Add Address details: every field stays
/// editable, and the Garuda API stores whatever the customer finally saves.
class PlaceAddressModel extends Equatable {
  /// Short heading for the confirm-location card, e.g. the road or locality name.
  final String title;

  /// Door number, when OSM knows it (rare in India): pre-fills House / Flat no.
  final String? houseNumber;

  /// Road and locality, e.g. "Bharathiar Road, Thalatheru": pre-fills Area / Road.
  final String area;
  final String city;
  final String state;
  final String pincode;

  const PlaceAddressModel({
    required this.title,
    this.houseNumber,
    required this.area,
    required this.city,
    required this.state,
    required this.pincode,
  });

  /// One line under the title: "Karaikal, Puducherry 609602".
  String get subtitle => [
    city,
    [state, pincode].where((s) => s.isNotEmpty).join(' '),
  ].where((s) => s.isNotEmpty).join(', ');

  /// #122's reply: the server already picked each part from Google's answer.
  factory PlaceAddressModel.fromApi(Map<String, dynamic> json) => PlaceAddressModel(
    title: json['title'] as String? ?? '',
    houseNumber: json['house_number'] as String?,
    area: json['area'] as String? ?? '',
    city: json['city'] as String? ?? '',
    state: json['state'] as String? ?? '',
    pincode: json['pincode'] as String? ?? '',
  );

  /// Parses Nominatim's `format=jsonv2` reply. Indian addresses rarely have every
  /// part, so each field falls back through the nearest coarser OSM key.
  factory PlaceAddressModel.fromNominatim(Map<String, dynamic> json) {
    final a = (json['address'] as Map<String, dynamic>?) ?? const {};
    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = (a[k] as String?)?.trim();
        if (v != null && v.isNotEmpty) return v;
      }
      return null;
    }

    final road = pick(['road', 'pedestrian', 'footway', 'residential']);
    final locality = pick(['neighbourhood', 'suburb', 'quarter', 'hamlet']);
    final city =
        pick([
          'city',
          'town',
          'village',
          'municipality',
          'county',
          'state_district',
        ]) ??
        '';
    final name = (json['name'] as String?)?.trim();

    return PlaceAddressModel(
      title: road ?? locality ?? ((name?.isNotEmpty ?? false) ? name! : city),
      houseNumber: pick(['house_number']),
      area: [road, locality].whereType<String>().join(', '),
      city: city,
      state: pick(['state']) ?? '',
      // Only a 6-digit PIN is useful; OSM sometimes has "609 602" or partial codes.
      pincode: _pin(a['postcode'] as String?),
    );
  }

  static String _pin(String? raw) {
    final digits = (raw ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.length == 6 ? digits : '';
  }

  @override
  List<Object?> get props => [title, houseNumber, area, city, state, pincode];
}
