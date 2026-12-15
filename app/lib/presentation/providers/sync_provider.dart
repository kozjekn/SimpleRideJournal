import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

enum SyncState { idle, syncing, success, error }

/// Owns every sync trigger, so there is exactly one place that decides when to
/// talk to the server. The repository's own single-flight guard makes overlapping
/// triggers harmless.
class SyncProvider extends ChangeNotifier with WidgetsBindingObserver {
  /// A resume shortly after a completed sync is not worth another round trip.
  static const Duration _resumeDebounce = Duration(seconds: 60);

  /// Backgrounding is the last chance to upload before the OS suspends us, so
  /// it gets a much shorter window — just long enough to absorb the
  /// hidden-then-paused double-fire some platforms emit.
  static const Duration _backgroundDebounce = Duration(seconds: 5);

  /// Regaining signal right after a sync failed offline is exactly when a retry
  /// is wanted, so the 60s resume window would be counterproductive here —
  /// [sync] debounces on attempt *completed*, failures included.
  static const Duration _reconnectDebounce = Duration(seconds: 5);

  final RideRepository _rideRepository;

  StreamSubscription<void>? _reconnectSub;

  /// [onConnectivityRestored] is a bare stream rather than the service itself so
  /// this provider stays free of platform plugins and tests can pump it.
  SyncProvider(
    this._rideRepository, {
    bool observeLifecycle = true,
    DateTime Function()? now,
    Stream<void>? onConnectivityRestored,
  }) : _now = now ?? DateTime.now {
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    _reconnectSub = onConnectivityRestored?.listen((_) {
      sync(debounce: _reconnectDebounce);
    });
  }

  /// Injectable so the debounce windows can be exercised without real waits.
  final DateTime Function() _now;

  bool _observingLifecycle = false;

  /// Set by [onSignedIn]. While null there is no account to sync, so lifecycle
  /// triggers stay quiet instead of reporting a "not signed in" error.
  String? _boundUserId;

  /// Bumped when a completed push changed something on the server. The ride
  /// list responds by refetching its first page and merging.
  int _dataVersion = 0;
  int get dataVersion => _dataVersion;

  /// Bumped when the bound account changed — sign-in, sign-out or a switch.
  ///
  /// Separate from [dataVersion] because the two call for opposite responses:
  /// an upload means "merge what changed", an account change means "everything
  /// on screen belongs to someone else, start over". One counter conflated them,
  /// which is why signing in used to bump the data counter unconditionally.
  int _accountVersion = 0;
  int get accountVersion => _accountVersion;

  SyncState _state = SyncState.idle;
  int _pendingCount = 0;
  DateTime? _lastSyncAt;
  DateTime? _lastAttemptCompletedAt;
  String? _lastError;

  SyncState get state => _state;
  bool get isSyncing => _state == SyncState.syncing;
  int get pendingCount => _pendingCount;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get lastError => _lastError;

  /// Called on every authentication — including app start — so a device that
  /// still holds another account's rides is cleaned before anything is uploaded.
  Future<void> onSignedIn(String userId) async {
    _boundUserId = userId;
    await _rideRepository.bindToUser(userId);
    // bindToUser may have just wiped another account's data, so the list has to
    // start over rather than merge.
    _accountVersion++;
    await refreshPendingCount();
    await sync(force: true);
  }

  Future<void> onSignedOut() async {
    _boundUserId = null;
    // Wipes the outbox too, so any ride that never uploaded is gone with it.
    await _rideRepository.clearAll();
    _accountVersion++;
    _pendingCount = 0;
    _lastSyncAt = null;
    _lastError = null;
    _state = SyncState.idle;
    notifyListeners();
  }

  /// The session died on its own (refresh token expired or revoked). Unlike a
  /// deliberate sign-out, the outbox is KEPT: those rides exist nowhere else, and
  /// the same account almost always signs back in on this device. The owner
  /// marker is left alone too, so a re-login keeps them and a different account
  /// still trips the wipe inside bindToUser.
  ///
  /// The caches go, though — they are server data this session can no longer
  /// prove it is entitled to.
  Future<void> onSessionExpired() async {
    _boundUserId = null;
    await _rideRepository.clearCaches();
    _state = SyncState.idle;
    _lastError = null;
    notifyListeners();
  }

  Future<void> refreshPendingCount() async {
    try {
      _pendingCount = await _rideRepository.pendingRideCount();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to count pending rides: $e');
    }
  }

  /// [debounce] overrides how recently a completed attempt suppresses this one;
  /// [force] skips the check entirely.
  Future<SyncOutcome> sync({bool force = false, Duration? debounce}) async {
    if (_boundUserId == null) return const SyncOutcome();

    if (!force && _lastAttemptCompletedAt != null) {
      final since = _now().difference(_lastAttemptCompletedAt!);
      if (since < (debounce ?? _resumeDebounce)) {
        return const SyncOutcome();
      }
    }

    _state = SyncState.syncing;
    _lastError = null;
    notifyListeners();

    final outcome = await _rideRepository.pushOutbox();
    _lastAttemptCompletedAt = _now();

    if (outcome.succeeded) {
      _state = SyncState.success;
      // The device's own clock: nothing is pulled any more, so there is no
      // server timestamp to prefer.
      _lastSyncAt = _now();
      if (outcome.didAnything) _dataVersion++;
    } else {
      _state = SyncState.error;
      _lastError = outcome.error;
    }

    await refreshPendingCount();
    notifyListeners();
    return outcome;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        sync();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // Best effort: the OS may suspend us mid-request. Nothing is lost if it
        // does — the ride stays in Hive marked pending and the next resume or
        // sign-in picks it up.
        sync(debounce: _backgroundDebounce);
      case AppLifecycleState.inactive:
        // Fires on every notification-shade pull and incoming call. Not a
        // signal that we are going away.
        break;
    }
  }

  @override
  void dispose() {
    _reconnectSub?.cancel();
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}
