/// Pagination metadata for list results.
class ApiMeta {
  final int count;
  final String? next;
  final String? previous;

  const ApiMeta({required this.count, this.next, this.previous});

  bool get hasMore => next != null;
}

/// A page of items plus pagination info.
class PaginatedResult<T> {
  final List<T> items;
  final ApiMeta meta;

  const PaginatedResult({required this.items, required this.meta});

  /// Wraps a complete, in-memory list as a single page.
  factory PaginatedResult.single(List<T> items) => PaginatedResult(
    items: items,
    meta: ApiMeta(count: items.length),
  );
}
