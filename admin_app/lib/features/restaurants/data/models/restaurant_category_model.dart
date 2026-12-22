import 'package:equatable/equatable.dart';

/// #86/#87 row: one customer Home category ("What's on your mind?" chip) and whether
/// this restaurant is listed under it.
class RestaurantCategoryModel extends Equatable {
  final String id;
  final String slug;
  final String name;
  final bool selected;

  const RestaurantCategoryModel({required this.id, required this.slug, required this.name, required this.selected});

  factory RestaurantCategoryModel.fromJson(Map<String, dynamic> json) => RestaurantCategoryModel(
    id: json['id'] as String,
    slug: json['slug'] as String? ?? '',
    name: json['name'] as String? ?? '',
    selected: json['selected'] as bool? ?? false,
  );

  @override
  List<Object?> get props => [id, slug, name, selected];
}
