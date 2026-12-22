import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// `food_type` enum strings, exactly as the API sends them.
const foodTypes = <String, String>{'veg': 'Veg', 'non_veg': 'Non-veg', 'egg': 'Egg', 'vegan': 'Vegan'};

class MenuCategoryModel extends Equatable {
  final String id;
  final String name;
  final int sortOrder;

  const MenuCategoryModel({required this.id, required this.name, required this.sortOrder});

  factory MenuCategoryModel.fromJson(Map<String, dynamic> json) => MenuCategoryModel(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    sortOrder: json['sort_order'] as int? ?? 0,
  );

  @override
  List<Object?> get props => [id, name, sortOrder];
}

/// `AdminFood` (#79-#83): every editable `foods` column.
class AdminFoodModel extends Equatable {
  final String id;
  final String? categoryId;
  final String name;
  final String description;
  final String? imageUrl;
  final String foodType;
  final double basePrice;
  final double discountAmount;
  final double gstRate;
  final bool isAvailable;
  final bool isInStock;
  final bool isBestseller;
  final int sortOrder;
  final double averageRating;
  final int totalReviews;

  const AdminFoodModel({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.foodType,
    required this.basePrice,
    required this.discountAmount,
    required this.gstRate,
    required this.isAvailable,
    required this.isInStock,
    required this.isBestseller,
    required this.sortOrder,
    required this.averageRating,
    required this.totalReviews,
  });

  factory AdminFoodModel.fromJson(Map<String, dynamic> json) => AdminFoodModel(
    id: json['id'] as String,
    categoryId: json['category_id'] as String?,
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    imageUrl: json['image_url'] as String?,
    foodType: json['food_type'] as String? ?? 'veg',
    basePrice: _parseDecimal(json['base_price']),
    discountAmount: _parseDecimal(json['discount_amount']),
    gstRate: _parseDecimal(json['gst_rate'], fallback: 5),
    isAvailable: json['is_available'] as bool? ?? true,
    isInStock: json['is_in_stock'] as bool? ?? true,
    isBestseller: json['is_bestseller'] as bool? ?? false,
    sortOrder: json['sort_order'] as int? ?? 0,
    averageRating: _parseDecimal(json['average_rating']),
    totalReviews: json['total_reviews'] as int? ?? 0,
  );

  /// Display only; the server prices orders itself.
  double get priceAfterDiscount => basePrice - discountAmount;

  bool get isVegetarian => foodType == 'veg' || foodType == 'vegan';

  @override
  List<Object?> get props => [
    id,
    categoryId,
    name,
    description,
    imageUrl,
    foodType,
    basePrice,
    discountAmount,
    gstRate,
    isAvailable,
    isInStock,
    isBestseller,
    sortOrder,
    averageRating,
    totalReviews,
  ];
}

/// #79: one restaurant's categories and every dish, available or not.
class FoodMenuModel extends Equatable {
  final String restaurantId;
  final String restaurantName;
  final List<MenuCategoryModel> categories;
  final List<AdminFoodModel> foods;

  const FoodMenuModel({
    required this.restaurantId,
    required this.restaurantName,
    required this.categories,
    required this.foods,
  });

  factory FoodMenuModel.fromJson(Map<String, dynamic> json) => FoodMenuModel(
    restaurantId: json['restaurant_id'] as String,
    restaurantName: json['restaurant_name'] as String? ?? '',
    categories: (json['categories'] as List<dynamic>? ?? const [])
        .map((c) => MenuCategoryModel.fromJson(c as Map<String, dynamic>))
        .toList(),
    foods: (json['foods'] as List<dynamic>? ?? const [])
        .map((f) => AdminFoodModel.fromJson(f as Map<String, dynamic>))
        .toList(),
  );

  FoodMenuModel copyWith({List<MenuCategoryModel>? categories, List<AdminFoodModel>? foods}) => FoodMenuModel(
    restaurantId: restaurantId,
    restaurantName: restaurantName,
    categories: categories ?? this.categories,
    foods: foods ?? this.foods,
  );

  @override
  List<Object?> get props => [restaurantId, restaurantName, categories, foods];
}
