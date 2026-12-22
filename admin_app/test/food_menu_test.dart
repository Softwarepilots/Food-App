import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/core/utils/validators.dart';
import 'package:garuda_admin/features/food_menus/data/datasources/food_menu_admin_remote_datasource.dart';
import 'package:garuda_admin/features/food_menus/data/models/food_menu_model.dart';
import 'package:garuda_admin/features/food_menus/presentation/providers/food_menu_provider.dart';
import 'package:garuda_admin/features/home_categories/data/models/home_category_model.dart';
import 'package:garuda_admin/features/restaurants/data/models/restaurant_category_model.dart';

Map<String, dynamic> _food(String id, {String name = 'Dosa', String? image, bool available = true}) => {
  'id': id,
  'restaurant_id': 'r-1',
  'category_id': null,
  'name': name,
  'description': null,
  'image_url': image,
  'food_type': 'veg',
  'base_price': '120.00',
  'discount_amount': '20.00',
  'gst_rate': '5.00',
  'is_available': available,
  'is_in_stock': true,
  'is_bestseller': false,
  'sort_order': 0,
  'average_rating': '0.00',
  'total_reviews': 0,
  'updated_at': '2026-12-22T00:00:00Z',
};

class _FakeApi extends FoodMenuAdminRemoteDataSource {
  _FakeApi() : super(Dio());

  final calls = <String>[];
  Object? failUpload;

  @override
  Future<FoodMenuModel> getMenu(String restaurantId) async => FoodMenuModel.fromJson({
    'restaurant_id': restaurantId,
    'restaurant_name': 'Saravana',
    'categories': [
      {'id': 'c-1', 'name': 'Tiffin', 'sort_order': 1},
    ],
    'foods': [_food('f-1')],
  });

  @override
  Future<AdminFoodModel> createFood(String restaurantId, Map<String, dynamic> body) async {
    calls.add('create ${body['name']}');
    return AdminFoodModel.fromJson(_food('f-2', name: body['name'] as String));
  }

  @override
  Future<AdminFoodModel> updateFood(String foodId, Map<String, dynamic> body) async {
    calls.add('update $foodId $body');
    return AdminFoodModel.fromJson(_food(foodId, available: body['is_available'] as bool? ?? true));
  }

  @override
  Future<AdminFoodModel> uploadImage(String foodId, List<int> bytes, String filename, String contentType) async {
    calls.add('image $foodId $contentType');
    if (failUpload case final e?) throw e;
    return AdminFoodModel.fromJson(_food(foodId, name: 'Idli', image: 'https://cdn/x.png'));
  }

  @override
  Future<void> deleteFood(String foodId) async => calls.add('delete $foodId');
}

void main() {
  late _FakeApi api;
  late ProviderContainer container;

  setUp(() async {
    api = _FakeApi();
    container = ProviderContainer(overrides: [foodMenuAdminRemoteDataSourceProvider.overrideWithValue(api)]);
    container.listen(foodMenuProvider('r-1'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
  });
  tearDown(() => container.dispose());

  FoodMenuNotifier notifier() => container.read(foodMenuProvider('r-1').notifier);
  FoodMenuModel menu() => container.read(foodMenuProvider('r-1')).menu!;

  test('loads the menu and parses decimal strings', () {
    expect(menu().restaurantName, 'Saravana');
    expect(menu().foods.single.priceAfterDiscount, 100);
  });

  test('adding a dish with a photo creates it, then uploads the photo', () async {
    final image = PickedImage(bytes: Uint8List(3), filename: 'idli.png', contentType: 'image/png');
    await notifier().saveFood(body: {'name': 'Idli'}, image: image);
    expect(api.calls, ['create Idli', 'image f-2 image/png']);
    expect(menu().foods.map((f) => f.id), ['f-1', 'f-2']);
    expect(menu().foods.last.imageUrl, 'https://cdn/x.png');
  });

  test('a failed photo upload still keeps the saved dish', () async {
    api.failUpload = const ServerException('Image upload failed.');
    final image = PickedImage(bytes: Uint8List(3), filename: 'a.jpg', contentType: 'image/jpeg');
    await expectLater(notifier().saveFood(body: {'name': 'Vada'}, image: image), throwsA(isA<ServerException>()));
    expect(menu().foods.any((f) => f.name == 'Vada'), isTrue);
  });

  test('availability toggle and delete update the list in place', () async {
    await notifier().setAvailable(menu().foods.single, false);
    expect(menu().foods.single.isAvailable, isFalse);
    await notifier().deleteFood('f-1');
    expect(menu().foods, isEmpty);
  });

  test('amount and percent validators mirror the foods CHECKs', () {
    expect(Validators.amount('120'), isNull);
    expect(Validators.amount('0'), isNotNull);
    expect(Validators.amount('12.345'), isNotNull);
    expect(Validators.amount('', allowZero: true), isNull);
    expect(Validators.amount('120', allowZero: true, below: 120), isNotNull);
    expect(Validators.percent('28', max: 28), isNull);
    expect(Validators.percent('28.5', max: 28), isNotNull);
    expect(PickedImage.contentTypeFor('PNG'), 'image/png');
  });

  test('Home category rows parse the selected flag', () {
    final c = RestaurantCategoryModel.fromJson({'id': 'c', 'slug': 'biryani', 'name': 'Biryani', 'selected': true});
    expect(c.selected, isTrue);
    expect(RestaurantCategoryModel.fromJson({'id': 'c'}).selected, isFalse);
  });

  test('Home Categories rows parse photo, order and tagged count', () {
    final c = HomeCategoryModel.fromJson({
      'id': 'c',
      'slug': 'biryani',
      'name': 'Biryani',
      'icon_url': 'https://cdn/b.jpg',
      'sort_order': 1,
      'restaurant_count': 3,
    });
    expect(c.hasPhoto, isTrue);
    expect(c.restaurantCount, 3);
    expect(HomeCategoryModel.fromJson({'id': 'x', 'icon_url': null}).hasPhoto, isFalse);
  });
}
