import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

/// Every icon name the backend accepts (`IconName` in `banners/schemas.py`), mapped to the
/// `IconData` this app ships — never a free-form asset path.
const Map<String, IconData> bannerIcons = {
  'local_offer': Icons.local_offer,
  'delivery_dining': Icons.delivery_dining,
  'local_shipping_outlined': Icons.local_shipping_outlined,
  'storefront_outlined': Icons.storefront_outlined,
  'restaurant_menu': Icons.restaurant_menu,
  'discount': Icons.discount,
  'celebration': Icons.celebration,
  'fastfood': Icons.fastfood,
};

IconData iconForBanner(String name) => bannerIcons[name] ?? Icons.local_offer;

/// `Banner` in docs/api-db/README.md section 2.10.
class BannerModel extends Equatable {
  final String id;
  final String title;
  final String? subtitle;
  final String iconName;
  final String backgroundColor;
  final String? imageUrl;
  final int sortOrder;
  final bool isActive;
  final DateTime createdAt;

  /// What a tap opens in the customer app (migration 0014): `restaurant` ([linkValue] =
  /// its id), `category` ([linkValue] = its slug) or `offers`. Null = display-only.
  final String? linkType;
  final String? linkValue;

  const BannerModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconName,
    required this.backgroundColor,
    required this.imageUrl,
    required this.sortOrder,
    required this.isActive,
    required this.createdAt,
    this.linkType,
    this.linkValue,
  });

  factory BannerModel.fromJson(Map<String, dynamic> json) => BannerModel(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    subtitle: json['subtitle'] as String?,
    iconName: json['icon_name'] as String? ?? 'local_offer',
    backgroundColor: json['background_color'] as String? ?? '#800020',
    imageUrl: json['image_url'] as String?,
    sortOrder: json['sort_order'] as int? ?? 0,
    isActive: json['is_active'] as bool? ?? true,
    createdAt: DateTime.parse(json['created_at'] as String),
    linkType: json['link_type'] as String?,
    linkValue: json['link_value'] as String?,
  );

  Color get color =>
      Color(int.parse(backgroundColor.substring(1), radix: 16) + 0xFF000000);

  @override
  List<Object?> get props => [
    id,
    title,
    subtitle,
    iconName,
    backgroundColor,
    imageUrl,
    sortOrder,
    isActive,
    createdAt,
    linkType,
    linkValue,
  ];
}
