import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/rider_document_model.dart';
import 'partner_provider.dart';

/// The Setup files that are already on the server (#58). Each file is uploaded the moment it's
/// chosen (#59), so closing the app or losing the connection never loses finished uploads.
/// autoDispose: another rider logging in on the same phone starts from their own list.
class RiderDocumentsNotifier
    extends AutoDisposeAsyncNotifier<List<RiderDocumentModel>> {
  @override
  Future<List<RiderDocumentModel>> build() =>
      ref.watch(partnerRemoteDataSourceProvider).getDocuments();

  Future<void> upload(
    RiderDocumentType type, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    final saved = await ref
        .read(partnerRemoteDataSourceProvider)
        .uploadDocument(type: type, fileName: fileName, bytes: bytes);
    state = AsyncValue.data([
      for (final d in state.valueOrNull ?? const <RiderDocumentModel>[])
        if (d.type != type) d,
      saved,
    ]);
  }
}

final riderDocumentsProvider =
    AsyncNotifierProvider.autoDispose<
      RiderDocumentsNotifier,
      List<RiderDocumentModel>
    >(RiderDocumentsNotifier.new);
