import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/network/api_response.dart';
import 'package:garuda_admin/features/users/data/datasources/admin_users_remote_datasource.dart';
import 'package:garuda_admin/features/users/data/models/admin_user_model.dart';
import 'package:garuda_admin/features/users/presentation/providers/admin_users_provider.dart';

/// Each getUsers call waits until the test completes it, so responses can arrive out of order.
class _ManualDataSource extends AdminUsersRemoteDataSource {
  _ManualDataSource() : super(Dio());

  final Map<String, Completer<PaginatedResult<AdminUserModel>>> pending = {};

  @override
  Future<PaginatedResult<AdminUserModel>> getUsers({
    String? role,
    String? search,
  }) => (pending[search ?? ''] = Completer()).future;
}

PaginatedResult<AdminUserModel> _named(String name) => PaginatedResult.single([
  AdminUserModel.fromJson({
    'id': name,
    'full_name': name,
    'phone_number': '',
    'role': 'customer',
  }),
]);

void main() {
  test(
    'an older search answering last does not overwrite the newer one',
    () async {
      final ds = _ManualDataSource();
      final container = ProviderContainer(
        overrides: [adminUsersRemoteDataSourceProvider.overrideWithValue(ds)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(adminUsersListProvider.notifier);
      await Future<void>.delayed(
        Duration.zero,
      ); // let build()'s initial load start
      ds.pending['']!.complete(_named('initial'));

      final older = notifier.setSearch('ra');
      final newer = notifier.setSearch('ravi');
      ds.pending['ravi']!.complete(_named('ravi'));
      await newer;
      ds.pending['ra']!.complete(_named('ra')); // arrives late
      await older;

      final state = container.read(adminUsersListProvider);
      expect(state.users.single.fullName, 'ravi');
      expect(state.isLoading, isFalse);
    },
  );
}
