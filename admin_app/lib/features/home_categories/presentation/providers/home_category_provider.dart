import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/home_category_remote_datasource.dart';
import '../../data/models/home_category_model.dart';

final homeCategoryRemoteDataSourceProvider = Provider<HomeCategoryRemoteDataSource>((ref) {
  return HomeCategoryRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

class HomeCategoryState extends Equatable {
  final List<HomeCategoryModel> categories;
  final bool isLoading;
  final Failure? failure;

  const HomeCategoryState({this.categories = const [], this.isLoading = false, this.failure});

  HomeCategoryState copyWith({
    List<HomeCategoryModel>? categories,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return HomeCategoryState(
      categories: categories ?? this.categories,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [categories, isLoading, failure];
}

/// A13 Home Categories. Writes throw to the screen (SnackBar); the loaded list stays.
class HomeCategoryNotifier extends Notifier<HomeCategoryState> {
  HomeCategoryRemoteDataSource get _ds => ref.read(homeCategoryRemoteDataSourceProvider);

  @override
  HomeCategoryState build() {
    Future.microtask(refresh);
    // The last saved list shows at once; the screen keeps it while the fresh one loads.
    return HomeCategoryState(categories: _ds.cachedAll() ?? const [], isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      state = state.copyWith(categories: await _ds.getAll(), isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, failure: Failure.fromException(e));
    }
  }

  void _put(HomeCategoryModel c) {
    final exists = state.categories.any((x) => x.id == c.id);
    final list = exists ? [for (final x in state.categories) x.id == c.id ? c : x] : [...state.categories, c];
    list.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    state = state.copyWith(categories: list);
  }

  Future<void> create(String name, {int? sortOrder}) async => _put(await _ds.create(name, sortOrder: sortOrder));

  Future<void> update(String id, {String? name, int? sortOrder}) async =>
      _put(await _ds.update(id, name: name, sortOrder: sortOrder));

  Future<void> uploadImage(String id, List<int> bytes, String filename, String contentType) async =>
      _put(await _ds.uploadImage(id, bytes, filename, contentType));

  Future<void> delete(String id) async {
    await _ds.delete(id);
    state = state.copyWith(
      categories: [
        for (final c in state.categories)
          if (c.id != id) c,
      ],
    );
  }
}

final homeCategoryProvider = NotifierProvider<HomeCategoryNotifier, HomeCategoryState>(HomeCategoryNotifier.new);
