import 'package:flutter/foundation.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/usecases/share_ride.dart';

/// Reads a ride from a share link.
///
/// Separate from RideDetailProvider because this one has no account behind it:
/// there is no outbox to prefer, no cache to fall back on and nothing to edit.
class SharedRideProvider extends ChangeNotifier {
  final ShareRide _shareRide;

  SharedRideProvider(this._shareRide);

  Ride? _ride;
  bool _isLoading = false;
  String? _error;

  Ride? get ride => _ride;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> load(String token) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _ride = await _shareRide.readShared(token);
      // An unknown token and a revoked one are the same 404, deliberately, so
      // the message cannot tell them apart either.
      if (_ride == null) {
        _error = 'This link is no longer available.';
      }
    } catch (e) {
      _error = 'Could not load this ride: $e';
    }

    _isLoading = false;
    notifyListeners();
  }
}
