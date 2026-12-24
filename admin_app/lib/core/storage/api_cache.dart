import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The last server reply for each screen's main read, kept on the device so a screen shows
/// it at once (on the next open, or the next launch) and then swaps in the fresh reply.
///
/// Entries are the raw JSON envelopes, parsed by the same code as a live reply: a model
/// change needs no migration, an entry that no longer parses is simply skipped. Everything
/// is wiped when the session ends (logout or expiry, via `SecureStorageService.clear`), so
/// the next person to sign in on the device never sees it. Best effort throughout: a cache
/// failure never fails a request.
class ApiCache {
  /// In-memory only: the default (tests, and until `main` opens the disk-backed one).
  ApiCache.memory() : _prefs = null;

  ApiCache._(this._prefs) {
    for (final key in _prefs!.keys) {
      if (!key.startsWith(_prefix)) continue;
      final value = _prefs.getString(key);
      if (value != null) _entries[key] = value;
    }
  }

  /// Opens the device-backed cache. Called once in `main` before `runApp`, so the first
  /// frame can already read it synchronously.
  static Future<ApiCache> open() async {
    try {
      return ApiCache._(
        await SharedPreferencesWithCache.create(
          cacheOptions: const SharedPreferencesWithCacheOptions(),
        ),
      );
    } catch (_) {
      return ApiCache.memory(); // storage unavailable: still works, just not across launches
    }
  }

  static const _prefix = 'api_cache:';

  final SharedPreferencesWithCache? _prefs;
  final Map<String, String> _entries = {};

  /// The entry saved under [key], parsed with [parse]; null when there is none or it no
  /// longer parses (an older app version wrote it).
  T? read<T>(String key, T Function(Map<String, dynamic> body) parse) {
    final raw = _entries['$_prefix$key'];
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Saves [body] (a reply's full JSON envelope) under [key]. Not awaited by callers.
  void write(String key, Map<String, dynamic>? body) {
    if (body == null) return;
    final String raw;
    try {
      raw = jsonEncode(body);
    } catch (_) {
      return;
    }
    _entries['$_prefix$key'] = raw;
    unawaited(_prefs?.setString('$_prefix$key', raw).catchError((_) {}));
  }

  Future<void> clear() async {
    final keys = _entries.keys.toList();
    _entries.clear();
    for (final key in keys) {
      try {
        await _prefs?.remove(key);
      } catch (_) {}
    }
  }
}

/// Overridden in `main` with [ApiCache.open]'s result.
final apiCacheProvider = Provider<ApiCache>((ref) => ApiCache.memory());

/// For an `AsyncNotifier.build`: returns [cached] at once (no spinner) and hands the fresh
/// reply to [onFresh] when it arrives; with nothing cached it simply returns [fetch]. A failed
/// background refresh keeps the cached copy on screen (e.g. offline).
FutureOr<T> cachedThenFresh<T>(
  Ref ref, {
  required T? cached,
  required Future<T> Function() fetch,
  required void Function(T fresh) onFresh,
}) {
  if (cached == null) return fetch();
  var current = true;
  ref.onDispose(
    () => current = false,
  ); // rebuilt or disposed: this reply is stale
  fetch().then((fresh) {
    if (current) onFresh(fresh);
  }, onError: (Object _) {});
  return cached;
}

/// For a `StreamProvider`: emits [cached] first (when there is one), then [fetch]'s reply.
/// A failed fetch after a cached copy keeps that copy on screen instead of an error.
Stream<T> cachedStream<T>(T? cached, Future<T> Function() fetch) async* {
  if (cached != null) yield cached;
  try {
    yield await fetch();
  } catch (_) {
    if (cached == null) rethrow;
  }
}

/// For an `AsyncNotifier.refresh`: fetches without a loading state (the screen keeps its
/// data, its pull-to-refresh spinner shows instead), and a failure only replaces [current]
/// when there is no data to keep.
Future<AsyncValue<T>> quietRefresh<T>(
  AsyncValue<T> current,
  Future<T> Function() fetch,
) async {
  final next = await AsyncValue.guard(fetch);
  return next.hasError && current.hasValue ? current : next;
}
