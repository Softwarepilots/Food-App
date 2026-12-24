import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../data/datasources/payout_admin_remote_datasource.dart';
import '../../data/models/payout_models.dart';

final payoutAdminRemoteDataSourceProvider =
    Provider<PayoutAdminRemoteDataSource>((ref) {
      return PayoutAdminRemoteDataSource(ref.watch(dioProvider));
    });

/// Saves a downloaded file. On web `saveFile` with bytes triggers a browser download; on
/// desktop/mobile it opens a save dialog. Behind a provider so tests can swap it.
final fileSaverProvider =
    Provider<Future<void> Function(String fileName, Uint8List bytes)>((ref) {
      return (fileName, bytes) async {
        await FilePicker.platform.saveFile(
          dialogTitle: 'Save statements',
          fileName: fileName,
          bytes: bytes,
        );
      };
    });

// ---------------------------------------------------------------------------
// Wallets tab (#113, #114)
// ---------------------------------------------------------------------------

class WalletBalancesState extends Equatable {
  final List<WalletBalanceModel> rows;
  final WalletParty party;
  final String search;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final Failure? failure;

  const WalletBalancesState({
    this.rows = const [],
    this.party = WalletParty.restaurant,
    this.search = '',
    this.page = 1,
    this.hasMore = false,
    this.isLoading = false,
    this.failure,
  });

  WalletBalancesState copyWith({
    List<WalletBalanceModel>? rows,
    WalletParty? party,
    String? search,
    int? page,
    bool? hasMore,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
  }) {
    return WalletBalancesState(
      rows: rows ?? this.rows,
      party: party ?? this.party,
      search: search ?? this.search,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
    rows,
    party,
    search,
    page,
    hasMore,
    isLoading,
    failure,
  ];
}

class WalletBalancesNotifier extends Notifier<WalletBalancesState> {
  @override
  WalletBalancesState build() {
    Future.microtask(refresh);
    return const WalletBalancesState(isLoading: true);
  }

  /// Bumped per request, so a slow response for an older filter can't overwrite a newer one.
  int _latestRequest = 0;

  Future<void> setParty(WalletParty party) async {
    if (party == state.party) return;
    // Clear the rows: restaurant rows under the Riders toggle would offer the wrong actions.
    state = state.copyWith(party: party, page: 1, rows: const []);
    await refresh();
  }

  Future<void> setSearch(String search) async {
    state = state.copyWith(search: search, page: 1);
    await refresh();
  }

  Future<void> goToPage(int page) async {
    if (page < 1) return;
    state = state.copyWith(page: page);
    await refresh();
  }

  Future<void> refresh() async {
    final request = ++_latestRequest;
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await ref
          .read(payoutAdminRemoteDataSourceProvider)
          .getBalances(
            party: state.party,
            search: state.search,
            page: state.page,
          );
      if (request != _latestRequest) return;
      state = state.copyWith(
        rows: result.items,
        hasMore: result.meta.hasMore,
        isLoading: false,
      );
    } catch (e) {
      if (request != _latestRequest) return;
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// #114. Throws the datasource's `AppException` so the dialog can show field errors; on
  /// success reloads the page, since the new balance can change the row order.
  Future<WalletEntryModel> addEntry({
    required WalletBalanceModel row,
    required WalletEntryKind kind,
    required double amount,
    String? note,
  }) async {
    final entry = await ref
        .read(payoutAdminRemoteDataSourceProvider)
        .createEntry(
          party: row.party,
          partyId: row.partyId,
          kind: kind,
          amount: amount,
          note: note,
        );
    await refresh();
    return entry;
  }
}

final walletBalancesProvider =
    NotifierProvider<WalletBalancesNotifier, WalletBalancesState>(
      WalletBalancesNotifier.new,
    );

// ---------------------------------------------------------------------------
// Statements tab (#115–#118)
// ---------------------------------------------------------------------------

/// #115 `status` values, in the order the filter shows them.
const List<String> statementStatusFilters = ['unpaid', 'paid', 'all'];

String statementStatusLabel(String status) => switch (status) {
  'unpaid' => 'Unpaid',
  'paid' => 'Paid',
  _ => 'All',
};

class PayoutStatementsState extends Equatable {
  final List<PayoutStatementModel> statements;
  final String status;

  /// `null` = restaurants and riders.
  final WalletParty? party;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final Failure? failure;
  final bool isGenerating;
  final bool isExporting;

  const PayoutStatementsState({
    this.statements = const [],
    this.status = 'unpaid',
    this.party,
    this.page = 1,
    this.hasMore = false,
    this.isLoading = false,
    this.failure,
    this.isGenerating = false,
    this.isExporting = false,
  });

  PayoutStatementsState copyWith({
    List<PayoutStatementModel>? statements,
    String? status,
    WalletParty? party,
    bool clearParty = false,
    int? page,
    bool? hasMore,
    bool? isLoading,
    Failure? failure,
    bool clearFailure = false,
    bool? isGenerating,
    bool? isExporting,
  }) {
    return PayoutStatementsState(
      statements: statements ?? this.statements,
      status: status ?? this.status,
      party: clearParty ? null : (party ?? this.party),
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      failure: clearFailure ? null : (failure ?? this.failure),
      isGenerating: isGenerating ?? this.isGenerating,
      isExporting: isExporting ?? this.isExporting,
    );
  }

  @override
  List<Object?> get props => [
    statements,
    status,
    party,
    page,
    hasMore,
    isLoading,
    failure,
    isGenerating,
    isExporting,
  ];
}

class PayoutStatementsNotifier extends Notifier<PayoutStatementsState> {
  @override
  PayoutStatementsState build() {
    Future.microtask(refresh);
    return const PayoutStatementsState(isLoading: true);
  }

  int _latestRequest = 0;

  PayoutAdminRemoteDataSource get _api =>
      ref.read(payoutAdminRemoteDataSourceProvider);

  Future<void> setStatus(String status) async {
    if (status == state.status) return;
    state = state.copyWith(status: status, page: 1);
    await refresh();
  }

  Future<void> setParty(WalletParty? party) async {
    if (party == state.party) return;
    state = state.copyWith(party: party, clearParty: party == null, page: 1);
    await refresh();
  }

  Future<void> goToPage(int page) async {
    if (page < 1) return;
    state = state.copyWith(page: page);
    await refresh();
  }

  Future<void> refresh() async {
    final request = ++_latestRequest;
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      final result = await _api.getStatements(
        status: state.status,
        party: state.party,
        page: state.page,
      );
      if (request != _latestRequest) return;
      state = state.copyWith(
        statements: result.items,
        hasMore: result.meta.hasMore,
        isLoading: false,
      );
    } catch (e) {
      if (request != _latestRequest) return;
      state = state.copyWith(
        isLoading: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// #116. Returns how many statements were created, or throws an `AppException`.
  Future<int> generate() async {
    state = state.copyWith(isGenerating: true);
    try {
      final created = await _api.generateStatements();
      state = state.copyWith(isGenerating: false, page: 1);
      await refresh();
      return created.length;
    } catch (_) {
      state = state.copyWith(isGenerating: false);
      rethrow;
    }
  }

  /// #117. Throws an `AppException` so the dialog can show it; on success swaps the row in place
  /// (it stays visible as Paid until the next reload, as confirmation).
  Future<PayoutStatementModel> markPaid(String id, String reference) async {
    final paid = await _api.markPaid(id, reference);
    state = state.copyWith(
      statements: [
        for (final s in state.statements)
          if (s.id == id) paid else s,
      ],
    );
    return paid;
  }

  /// #118 for the current status filter, then hands the bytes to [fileSaverProvider].
  /// Returns the file name, or throws an `AppException`.
  Future<String> downloadCsv() async {
    state = state.copyWith(isExporting: true);
    try {
      final csv = await _api.exportStatements(status: state.status);
      await ref.read(fileSaverProvider)(
        csv.fileName,
        Uint8List.fromList(csv.bytes),
      );
      state = state.copyWith(isExporting: false);
      return csv.fileName;
    } catch (_) {
      state = state.copyWith(isExporting: false);
      rethrow;
    }
  }
}

final payoutStatementsProvider =
    NotifierProvider<PayoutStatementsNotifier, PayoutStatementsState>(
      PayoutStatementsNotifier.new,
    );
