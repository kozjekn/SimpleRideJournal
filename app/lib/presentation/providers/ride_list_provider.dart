import 'package:flutter/foundation.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/usecases/delete_ride.dart';
import 'package:ride_journal/domain/usecases/get_outbox_rides.dart';
import 'package:ride_journal/domain/usecases/get_ride_page.dart';
import 'package:ride_journal/domain/usecases/push_outbox.dart';

class RideListProvider extends ChangeNotifier {
  static const int pageSize = 20;

  final GetRidePage _getRidePage;
  final GetOutboxRides _getOutboxRides;
  final DeleteRide _deleteRide;
  final PushOutbox _pushOutbox;

  RideListProvider({
    required GetRidePage getRidePage,
    required GetOutboxRides getOutboxRides,
    required DeleteRide deleteRide,
    required PushOutbox pushOutbox,
  })  : _getRidePage = getRidePage,
        _getOutboxRides = getOutboxRides,
        _deleteRide = deleteRide,
        _pushOutbox = pushOutbox;

  /// Rides waiting to upload, pinned above the server pages.
  ///
  /// Kept in its own list rather than merged, so a page fetch can replace the
  /// server side without disturbing them — and so the paging offset never sees
  /// them.
  List<RideSummary> _outboxRows = const [];
  List<RideSummary> _serverRows = const [];

  /// Offset into the SERVER list only. Never `rides.length`: the pinned rows are
  /// not server rows, and counting them would skip a page of real rides on every
  /// fetch.
  int _skip = 0;
  bool _hasMore = true;

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isRefreshing = false;
  bool _isStale = false;
  String? _error;
  String? _syncError;

  /// Outbox first, then the server pages, deduplicated.
  ///
  /// The dedupe is load-bearing rather than cosmetic: a just-accepted ride is
  /// removed from the outbox and appears in the first server page, and between
  /// those two reads it is briefly in both — which throws on duplicate
  /// Dismissible keys in the list.
  List<RideSummary> get rides {
    final seen = <String>{};
    return [
      for (final row in _outboxRows)
        if (seen.add(row.id)) row,
      for (final row in _serverRows)
        if (seen.add(row.id)) row,
    ];
  }

  bool get isLoading => _isLoading;

  /// Separate from [isLoading] so a pull-to-refresh does not replace the list
  /// with a full-screen spinner.
  bool get isRefreshing => _isRefreshing;

  bool get isLoadingMore => _isLoadingMore;
  bool get hasMore => _hasMore;

  /// True when the list is being rendered from the local cache because the
  /// server could not be reached. Usable, just not current.
  bool get isStale => _isStale;

  String? get error => _error;
  String? get syncError => _syncError;

  /// Rides still waiting to upload.
  int get pendingCount =>
      _outboxRows.where((r) => r.uploadError == null).length;

  /// Rides the server refused permanently.
  int get rejectedCount =>
      _outboxRows.where((r) => r.uploadError != null).length;

  /// First paint.
  ///
  /// Reads the outbox before the network, so a ride recorded seconds ago is on
  /// screen without waiting for a round trip.
  Future<void> load() async {
    _isLoading = rides.isEmpty;
    _error = null;
    notifyListeners();

    _outboxRows = await _safeOutbox();
    notifyListeners();

    await _fetchFirstPage();

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || _isLoading || _isRefreshing || !_hasMore) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final result = await _getRidePage(skip: _skip, limit: pageSize);

      // Dedupe on append: with offset paging, a ride accepted between two
      // requests shifts everything down and re-serves a row.
      final seen = _serverRows.map((r) => r.id).toSet();
      _serverRows = [
        ..._serverRows,
        ...result.page.items.where((r) => seen.add(r.id)),
      ];

      // Advances by the SERVER page length.
      _skip += result.page.items.length;
      _hasMore = result.page.hasMore;
      _isStale = result.source == RideSource.cache;
      if (result.error != null) _error = result.error;
    } catch (e) {
      _error = 'Failed to load more rides: $e';
    }

    _isLoadingMore = false;
    notifyListeners();
  }

  /// Pull-to-refresh.
  ///
  /// Pushes first, so a ride recorded offline reaches the server before page 0
  /// is fetched and therefore shows up in it, rather than staying pinned for one
  /// more cycle.
  Future<void> refresh() async {
    _isRefreshing = true;
    _syncError = null;
    notifyListeners();

    final outcome = await _pushOutbox();
    if (!outcome.succeeded) _syncError = outcome.error;

    _outboxRows = await _safeOutbox();
    await _fetchFirstPage(rebuildCache: true);

    _isRefreshing = false;
    notifyListeners();
  }

  /// An upload finished and changed something server-side.
  ///
  /// Refetches page 0 and merges by id rather than resetting paging: a
  /// just-accepted ride belongs at the top of the server list, and a user who
  /// has scrolled eight pages down should not be thrown back to it.
  Future<void> onUploadsCompleted() async {
    _outboxRows = await _safeOutbox();

    try {
      final result = await _getRidePage(skip: 0, limit: pageSize);
      final byId = {for (final row in _serverRows) row.id: row};
      for (final row in result.page.items) {
        byId[row.id] = row;
      }
      _serverRows = byId.values.toList()
        ..sort((a, b) => b.startTime.compareTo(a.startTime));
      _isStale = result.source == RideSource.cache;
    } catch (e) {
      _error = 'Failed to refresh rides: $e';
    }

    notifyListeners();
  }

  /// The bound account changed. Everything on screen belongs to someone else.
  void reset() {
    _outboxRows = const [];
    _serverRows = const [];
    _skip = 0;
    _hasMore = true;
    _isStale = false;
    _error = null;
    _syncError = null;
    notifyListeners();
  }

  Future<void> deleteRide(String id) async {
    try {
      await _deleteRide(id);
      _outboxRows = _outboxRows.where((r) => r.id != id).toList();
      _serverRows = _serverRows.where((r) => r.id != id).toList();
      notifyListeners();
    } catch (e) {
      _error = 'Failed to delete ride: $e';
      notifyListeners();
    }
  }

  Future<void> _fetchFirstPage({bool rebuildCache = false}) async {
    try {
      final result = await _getRidePage(
        skip: 0,
        limit: pageSize,
        rebuildCache: rebuildCache,
      );

      _serverRows = result.page.items;
      _skip = result.page.items.length;
      _hasMore = result.page.hasMore;
      _isStale = result.source == RideSource.cache;

      // A cache read is not an error: the list is usable, it is just not
      // current, and that renders as a banner so pull-to-refresh stays
      // reachable. It only becomes an error when there is nothing to show.
      _error = (_isStale && result.page.items.isEmpty && _outboxRows.isEmpty)
          ? result.error
          : null;
    } catch (e) {
      _error = 'Failed to load rides: $e';
    }
  }

  Future<List<RideSummary>> _safeOutbox() async {
    try {
      return await _getOutboxRides();
    } catch (e) {
      // The outbox is local, so a failure here is a storage problem rather than
      // a network one — surface it, but do not lose the server rows over it.
      _error = 'Failed to read pending rides: $e';
      return _outboxRows;
    }
  }
}
