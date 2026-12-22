import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../data/datasources/gig_admin_remote_datasource.dart';
import '../../data/models/gig_model.dart';

final gigAdminRemoteDataSourceProvider = Provider<GigAdminRemoteDataSource>((
  ref,
) {
  return GigAdminRemoteDataSource(ref.watch(dioProvider));
});

class GigAdminState extends Equatable {
  final List<GigModel> gigs;
  final bool isLoading;
  final Failure? failure;

  const GigAdminState({
    this.gigs = const [],
    this.isLoading = false,
    this.failure,
  });

  GigAdminState copyWith({
    List<GigModel>? gigs,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return GigAdminState(
      gigs: gigs ?? this.gigs,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [gigs, isLoading, failure];
}

class GigAdminNotifier extends Notifier<GigAdminState> {
  @override
  GigAdminState build() {
    Future.microtask(refresh);
    return const GigAdminState(isLoading: true);
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final gigs = await ref.read(gigAdminRemoteDataSourceProvider).getGigs();
      state = state.copyWith(gigs: gigs, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  Future<void> create(Map<String, dynamic> body) async {
    await ref.read(gigAdminRemoteDataSourceProvider).create(body);
    await refresh(); // the server decides where it sorts
  }
}

final gigAdminProvider = NotifierProvider<GigAdminNotifier, GigAdminState>(
  GigAdminNotifier.new,
);
