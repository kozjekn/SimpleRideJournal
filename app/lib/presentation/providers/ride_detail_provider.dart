import 'package:flutter/foundation.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/usecases/get_ride_detail.dart';
import 'package:ride_journal/domain/usecases/update_ride_meta.dart';

class RideDetailProvider extends ChangeNotifier {
  final GetRideDetail _getRideDetail;
  final UpdateRideMeta _updateRideMeta;

  RideDetailProvider({
    required GetRideDetail getRideDetail,
    required UpdateRideMeta updateRideMeta,
  })  : _getRideDetail = getRideDetail,
        _updateRideMeta = updateRideMeta;

  Ride? _ride;
  RideSource? _source;
  bool _isLoading = false;
  String? _error;

  /// The ride this provider is currently supposed to be showing.
  ///
  /// Guards against a late response for a ride the user has already navigated
  /// away from: this provider is registered once and shared across every push of
  /// the detail page, so two quick taps genuinely interleave and the slower
  /// response would otherwise win.
  String? _requestedId;

  Ride? get ride => _ride;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Rendering from the local cache because the server was unreachable. The map
  /// and charts work; the numbers may predate a re-evaluation.
  bool get isStale => _source == RideSource.cache;

  /// This ride has never reached the server, so it has no outline and no
  /// server-evaluated stats yet.
  bool get isPendingUpload => _source == RideSource.outbox;

  Future<void> loadRide(String id) async {
    // Keep the current ride on screen when reloading the same one, so a refresh
    // is not a spinner flashing over content that is already correct.
    if (_ride?.id != id) _ride = null;

    _requestedId = id;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _getRideDetail(id);

      // Superseded by a newer request; drop this one silently.
      if (_requestedId != id) return;

      _ride = result.ride;
      _source = result.source;
      // A cached ride is not an error — isStale covers that case.
      _error = result.ride == null ? (result.error ?? 'Ride not found') : null;
    } catch (e) {
      if (_requestedId != id) return;
      _error = 'Failed to load ride: $e';
    } finally {
      if (_requestedId == id) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Applies optimistically and queues the change.
  ///
  /// There is no rollback on failure: the change stays queued and replays when
  /// the network returns, which is the entire point of an op queue.
  Future<void> rename(String name) async {
    final current = _ride;
    if (current == null) return;

    _ride = current.copyWith(name: name);
    notifyListeners();
    await _updateRideMeta(current.id, name: name);
  }

  Future<void> setVisibility(RideVisibility visibility) async {
    final current = _ride;
    if (current == null) return;

    _ride = current.copyWith(visibility: visibility);
    notifyListeners();
    await _updateRideMeta(current.id, visibility: visibility);
  }
}
