namespace RideJournal.Application.Common;

/// <summary>
/// One page of a skip/limit list.
/// </summary>
/// <remarks>
/// Carries <see cref="HasMore"/> rather than a total count. A total costs a
/// second <c>CountDocuments</c> against the same filter on every page, and the
/// only consumer is infinite scroll, which needs to know whether to ask again
/// and nothing else. Handlers derive the flag by fetching <c>limit + 1</c> rows
/// and returning <c>limit</c>.
/// </remarks>
public class PagedResult<T>
{
    public List<T> Items { get; set; } = new();
    public bool HasMore { get; set; }

    public PagedResult() { }

    public PagedResult(List<T> items, bool hasMore)
    {
        Items = items;
        HasMore = hasMore;
    }

    public static PagedResult<T> Empty() => new(new List<T>(), false);

    /// <summary>
    /// Splits a <c>limit + 1</c> result into a page of at most
    /// <paramref name="limit"/> items plus the has-more flag.
    /// </summary>
    public static PagedResult<T> FromOverfetch(List<T> fetched, int limit)
    {
        var hasMore = fetched.Count > limit;
        return new PagedResult<T>(
            hasMore ? fetched.Take(limit).ToList() : fetched,
            hasMore);
    }

    public PagedResult<TOut> Map<TOut>(Func<List<T>, List<TOut>> project) =>
        new(project(Items), HasMore);
}
