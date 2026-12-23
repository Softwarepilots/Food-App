import 'package:equatable/equatable.dart';

class UserModel extends Equatable {
  final String id;
  final String? email;
  final String phoneNumber;
  final String fullName;
  final String role;

  /// 'male', 'female', 'other', or null when never given (users.gender).
  final String? gender;

  const UserModel({
    required this.id,
    this.email,
    required this.phoneNumber,
    required this.fullName,
    required this.role,
    this.gender,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as String,
        email: json['email'] as String?,
        phoneNumber: json['phone_number'] as String? ?? '',
        fullName: json['full_name'] as String? ?? '',
        role: json['role'] as String? ?? 'delivery_partner',
        gender: json['gender'] as String?,
      );

  bool get isDeliveryPartner => role == 'delivery_partner';

  /// Short ID shown on the Pilot's profile card, e.g. "RDG-3F9A1C". Derived from the
  /// user id so it needs no extra column; it's a display label, never sent to the API.
  String get pilotCode => 'RDG-${id.replaceAll('-', '').substring(0, 6).toUpperCase()}';

  @override
  List<Object?> get props => [id, email, phoneNumber, fullName, role, gender];
}

class AuthResultModel {
  final UserModel user;
  final String accessToken;
  final String refreshToken;

  const AuthResultModel({required this.user, required this.accessToken, required this.refreshToken});

  factory AuthResultModel.fromJson(Map<String, dynamic> json) => AuthResultModel(
        user: UserModel.fromJson(json['user'] as Map<String, dynamic>),
        accessToken: json['access'] as String,
        refreshToken: json['refresh'] as String,
      );
}
