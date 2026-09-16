/// One skip/limit page from the server.
///
/// Carries [hasMore] rather than a total: a total costs the backend a count
/// query on every page, and the only consumer is infinite scroll, which needs
/// to know whether to ask again and nothing else.
class PagedResult<T> {
  final List<T> items;
  final bool hasMore;

  const PagedResult({required this.items, required this.hasMore});

  const PagedResult.empty() : items = const [], hasMore = false;

  PagedResult<R> map<R>(R Function(T) transform) => PagedResult(
    items: items.map(transform).toList(),
    hasMore: hasMore,
  );
}
