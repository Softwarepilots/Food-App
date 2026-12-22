import 'package:equatable/equatable.dart';

/// #88-#92: one customer Home "What's on your mind?" tile.
class HomeCategoryModel extends Equatable {
  final String id;
  final String slug;
  final String name;
  final String? iconUrl;
  final int sortOrder;

  /// Restaurants an admin linked to it (#87). Dish-keyword matches aren't counted.
  final int restaurantCount;

  const HomeCategoryModel({
    required this.id,
    required this.slug,
    required this.name,
    required this.iconUrl,
    required this.sortOrder,
    required this.restaurantCount,
  });

  factory HomeCategoryModel.fromJson(Map<String, dynamic> json) => HomeCategoryModel(
    id: json['id'] as String,
    slug: json['slug'] as String? ?? '',
    name: json['name'] as String? ?? '',
    iconUrl: json['icon_url'] as String?,
    sortOrder: json['sort_order'] as int? ?? 0,
    restaurantCount: json['restaurant_count'] as int? ?? 0,
  );

  bool get hasPhoto => (iconUrl ?? '').isNotEmpty;

  @override
  List<Object?> get props => [id, slug, name, iconUrl, sortOrder, restaurantCount];
}
