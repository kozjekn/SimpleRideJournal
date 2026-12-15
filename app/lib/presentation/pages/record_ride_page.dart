import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/core/error/exceptions.dart';
import 'package:ride_journal/core/services/location_service.dart';
import 'package:ride_journal/core/utils/format_utils.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/presentation/providers/record_ride_provider.dart';
import 'package:ride_journal/presentation/widgets/web_recording_notice.dart';

enum _GateState { acquiring, ready, failed }

class RecordRidePage extends StatefulWidget {
  const RecordRidePage({super.key});

  @override
  State<RecordRidePage> createState() => _RecordRidePageState();
}

/// Holds the map and the Start Ride button back until the rider's position is
/// known, so the ride never opens on a map of somewhere else.
///
/// The gate lives here rather than in [RecordRideProvider] because that
/// provider is app-scoped and outlives this page — an "acquiring" flag on it
/// would still be set the next time the page is pushed.
class _RecordRidePageState extends State<RecordRidePage>
    with WidgetsBindingObserver {
  /// Only ever used for a ride that is already recording — see [_acquire].
  static const LatLng _fallbackCenter = LatLng(46.0569, 14.5058); // Ljubljana
  static const Duration _acquireTimeout = Duration(seconds: 15);
  static const Duration _retryInterval = Duration(seconds: 10);

  _GateState _gate = _GateState.acquiring;
  LatLng? _center;
  LocationException? _failure;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _acquire();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the system settings screen is the usual way a rider fixes
  /// this, so retry immediately instead of waiting out the timer.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _gate == _GateState.failed) {
      _acquire();
    }
  }

  Future<void> _acquire() async {
    _retryTimer?.cancel();
    final provider = context.read<RecordRideProvider>();

    // Resuming a recovered ride pushes this page mid-recording: the position
    // stream is already live, so gating it would interrupt an active ride.
    if (provider.state == RecordingState.recording) {
      _ready(_knownCenter(provider) ?? _fallbackCenter);
      return;
    }

    final known = _knownCenter(provider);
    if (known != null) {
      _ready(known);
      return;
    }

    setState(() {
      _gate = _GateState.acquiring;
      _failure = null;
    });

    try {
      final service = sl<LocationService>();
      await service.ensurePermissions();
      final position = await service.getCurrentPosition(
        timeout: _acquireTimeout,
      );
      if (!mounted) return;
      _ready(LatLng(position.latitude, position.longitude));
    } on LocationException catch (e) {
      _fail(e);
    } catch (e) {
      _fail(LocationException('$e'));
    }
  }

  LatLng? _knownCenter(RecordRideProvider provider) {
    final position = provider.lastPosition;
    if (position != null) {
      return LatLng(position.latitude, position.longitude);
    }
    final points = provider.routePoints;
    if (points.isNotEmpty) {
      return LatLng(points.last.latitude, points.last.longitude);
    }
    return null;
  }

  void _ready(LatLng center) {
    if (!mounted) return;
    setState(() {
      _center = center;
      _gate = _GateState.ready;
      _failure = null;
    });
  }

  void _fail(LocationException failure) {
    if (!mounted) return;
    setState(() {
      _failure = failure;
      _gate = _GateState.failed;
    });
    // A denial is not worth re-asking on a timer — ensurePermissions() would
    // re-prompt, and on some platforms that means a dialog every 10 seconds.
    // Those recover via the button or the lifecycle hook above.
    if (_autoRetries(failure.reason)) {
      _retryTimer = Timer(_retryInterval, _acquire);
    }
  }

  bool _autoRetries(LocationFailure reason) =>
      reason == LocationFailure.noFix ||
      reason == LocationFailure.servicesOff;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Record Ride'),
        leading: Consumer<RecordRideProvider>(
          builder: (context, provider, _) {
            return IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () async {
                if (provider.state == RecordingState.recording) {
                  final shouldLeave = await _showExitConfirmation(context);
                  if (shouldLeave && context.mounted) {
                    await provider.stopRecording();
                    if (context.mounted) Navigator.of(context).pop();
                  }
                } else {
                  Navigator.of(context).pop();
                }
              },
            );
          },
        ),
      ),
      body: switch (_gate) {
        _GateState.acquiring => const _AcquiringLocation(),
        _GateState.failed => _LocationUnavailable(
          failure: _failure!,
          retrying: _autoRetries(_failure!.reason),
          onRetry: _acquire,
        ),
        _GateState.ready => _buildRecorder(_center!),
      },
    );
  }

  Widget _buildRecorder(LatLng center) {
    return Column(
      children: [
        // The map is intentionally OUTSIDE any Consumer: it subscribes to the
        // provider itself, so the 1-second duration tick does not rebuild the
        // whole FlutterMap subtree.
        Expanded(child: _LiveMap(initialCenter: center)),
        const _ControlDeck(),
      ],
    );
  }

  Future<bool> _showExitConfirmation(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop Recording?'),
        content: const Text(
          'You have an active ride recording. '
          'Do you want to stop and save it before leaving?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop & Save'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

class _AcquiringLocation extends StatelessWidget {
  const _AcquiringLocation();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 20),
          Text('Getting your location…', style: TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}

/// Shown instead of the map when no fix could be obtained, with the one action
/// that actually fixes the rider's particular problem.
class _LocationUnavailable extends StatelessWidget {
  final LocationException failure;
  final bool retrying;
  final Future<void> Function() onRetry;

  const _LocationUnavailable({
    required this.failure,
    required this.retrying,
    required this.onRetry,
  });

  /// Opening system settings is meaningless on web, so those cases degrade to a
  /// plain retry.
  bool get _canOpenSettings =>
      sl<LocationService>().capabilities.canOpenSystemSettings &&
      (failure.reason == LocationFailure.servicesOff ||
          failure.reason == LocationFailure.permissionDeniedForever);

  String get _actionLabel {
    if (!_canOpenSettings) {
      return failure.reason == LocationFailure.permissionDenied
          ? 'Allow location access'
          : 'Try again';
    }
    return failure.reason == LocationFailure.servicesOff
        ? 'Turn on location services'
        : 'Open settings';
  }

  Future<void> _onPressed() async {
    if (_canOpenSettings) {
      await sl<LocationService>().openSystemSettings(failure.reason);
      // The lifecycle hook re-acquires when the rider comes back.
      return;
    }
    await onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.location_disabled,
              size: 64,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 20),
            Text(
              'Having trouble getting your location',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              failure.reason == LocationFailure.noFix
                  ? 'Make sure location services are turned on and you have a '
                        'clear view of the sky.'
                  : failure.message,
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _onPressed,
                child: Text(_actionLabel, style: const TextStyle(fontSize: 16)),
              ),
            ),
            if (retrying) ...[
              const SizedBox(height: 16),
              Text(
                'Still trying…',
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
/// The live tracking map.
///
/// Stateful and owning a [MapController], because `MapOptions.initialCenter` is
/// read exactly once when flutter_map creates its state — the previous
/// stateless version recomputed a centre on every rebuild and threw it away,
/// leaving the camera pinned wherever it started.
class _LiveMap extends StatefulWidget {
  /// The rider's position, already resolved by the gate in
  /// [_RecordRidePageState] — this widget never has to guess a centre.
  final LatLng initialCenter;

  const _LiveMap({required this.initialCenter});

  @override
  State<_LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<_LiveMap> {
  static const double _followZoom = 16.0;

  final MapController _mapController = MapController();

  /// Auto-follow, disabled as soon as the user pans so the camera stops
  /// fighting them, and restored by the re-centre button.
  bool _following = true;
  bool _mapReady = false;
  LatLng? _lastCentered;

  void _recenter(LatLng target) {
    if (!_mapReady) return;
    // Skip no-op moves so a stationary rider doesn't churn the camera.
    if (_lastCentered == target) return;
    _lastCentered = target;
    _mapController.move(target, _mapController.camera.zoom);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RecordRideProvider>();

    final points = provider.routePoints
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();

    // Driven by the live position, not the thinned track, so the marker and
    // camera keep up even while points are being dropped.
    final live = provider.lastPosition;
    final livePoint = live != null
        ? LatLng(live.latitude, live.longitude)
        : (points.isNotEmpty ? points.last : null);

    if (_following && livePoint != null) {
      // Camera moves are side effects; defer past this build.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _recenter(livePoint));
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: widget.initialCenter,
            initialZoom: _followZoom,
            keepAlive: true,
            onMapReady: () => _mapReady = true,
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _following) {
                setState(() => _following = false);
              }
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'dev.kozjek.ride',
            ),
            if (points.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: points,
                    strokeWidth: 4.0,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            if (livePoint != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: livePoint,
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),

        if (!_following)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.small(
              heroTag: 'recenter',
              tooltip: 'Center on my location',
              onPressed: () {
                setState(() => _following = true);
                if (livePoint != null) {
                  _lastCentered = null; // force the move
                  _recenter(livePoint);
                }
              },
              child: const Icon(Icons.my_location),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }
}

class _WarningBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _WarningBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.orange.shade900,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, size: 18, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: Colors.white),
            visualDensity: VisualDensity.compact,
            onPressed: onDismiss,
            tooltip: 'Dismiss',
          ),
        ],
      ),
    );
  }
}

/// The bottom of the recording screen: a large elapsed timer, two secondary
/// stats and the start/stop button.
///
/// `const`, and it takes no provider, so the deck's structure is built once. The
/// narrow Selectors inside are what the 1 Hz tick actually rebuilds — not the
/// map, not the warning banner, not the wake-lock strip and not the button.
class _ControlDeck extends StatelessWidget {
  const _ControlDeck();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Selector<RecordRideProvider, String?>(
            selector: (_, p) => p.warning,
            builder: (context, warning, _) => warning == null
                ? const SizedBox.shrink()
                : _WarningBanner(
                    message: warning,
                    onDismiss: context.read<RecordRideProvider>().clearWarning,
                  ),
          ),

          // Web can't track with the screen off. Say so, truthfully, based on
          // whether the wake lock is actually held.
          if (kIsWeb)
            Selector<RecordRideProvider, (RecordingState, bool)>(
              selector: (_, p) => (p.state, p.wakeLockHeld),
              builder: (context, s, _) => s.$1 == RecordingState.recording
                  ? WebWakeLockStrip(held: s.$2)
                  : const SizedBox.shrink(),
            ),

          const _TimerPanel(),

          Selector<RecordRideProvider, RecordingState>(
            selector: (_, p) => p.state,
            builder: (context, state, child) => _ControlButton(
              provider: context.read<RecordRideProvider>(),
            ),
          ),
        ],
      ),
    );
  }
}

/// The recorded time, and the two numbers next to it.
///
/// Rendered at rest as well as while recording, dimmed. Showing it only while
/// recording meant tapping Start shrank the map by ~60px, which made the live
/// map visibly re-fit its camera at the exact moment the rider was watching for
/// the ride to begin.
class _TimerPanel extends StatelessWidget {
  const _TimerPanel();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A 48pt timer plus stats plus a 60pt button leaves nothing of the map on a
    // short screen or in landscape.
    final compact = MediaQuery.sizeOf(context).height < 640;

    return Selector<RecordRideProvider, (RecordingState, Duration, double, double)>(
      selector: (_, p) =>
          (p.state, p.elapsed, p.distanceMeters, p.currentSpeedKmh),
      builder: (context, s, _) {
        final (state, elapsed, distance, speed) = s;
        final live = state == RecordingState.recording;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Column(
            children: [
              Text(
                FormatUtils.formatDurationClock(elapsed),
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontSize: compact ? 34 : 48,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  // Tabular figures: with a 1 Hz update and proportional digits
                  // the whole timer jitters sideways every second.
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: live ? Colors.white : Colors.white24,
                ),
              ),
              Text(
                live ? 'RECORDING TIME' : 'READY TO RECORD',
                style: theme.textTheme.bodySmall?.copyWith(letterSpacing: 0.8),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _LiveStat(
                    label: 'Distance',
                    value: FormatUtils.formatDistance(distance),
                    dimmed: !live,
                  ),
                  Container(width: 1, height: 32, color: Colors.white12),
                  _LiveStat(
                    label: 'Speed',
                    value: FormatUtils.formatSpeed(speed),
                    dimmed: !live,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiveStat extends StatelessWidget {
  final String label;
  final String value;

  /// Greyed while the deck is showing its at-rest state.
  final bool dimmed;

  const _LiveStat({
    required this.label,
    required this.value,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            color: dimmed ? Colors.white38 : null,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  final RecordRideProvider provider;

  const _ControlButton({required this.provider});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: double.infinity,
          height: 60,
          child: _buildButton(context),
        ),
      ),
    );
  }

  Future<void> _start(BuildContext context) async {
    // One-time explanation of the browser's screen-off limitation before the
    // first web recording.
    if (kIsWeb && !await WebRecordingNotice.hasAcknowledged()) {
      if (!context.mounted) return;
      final proceed = await WebRecordingNotice.show(context);
      if (!proceed || !context.mounted) return;
    }
    await provider.startRecording();
  }

  Widget _buildButton(BuildContext context) {
    switch (provider.state) {
      case RecordingState.idle:
        return ElevatedButton.icon(
          onPressed: () => _start(context),
          icon: const Icon(Icons.play_arrow, size: 28),
          label: const Text('Start Ride', style: TextStyle(fontSize: 18)),
        );
      case RecordingState.recording:
        return ElevatedButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final navigator = Navigator.of(context);
            final ride = await provider.stopRecording();
            if (ride == null) return;
            // Unconditional. The upload is deliberately not awaited here — that
            // would hold the Stop button behind a multi-megabyte request on a bad
            // connection, at the exact moment the rider wants to put the phone
            // away — so at this instant the ride is always still pending. The
            // list's own badge reports what happens next.
            messenger.showSnackBar(
              const SnackBar(content: Text('Ride saved — uploading…')),
            );
            navigator.pop();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          icon: const Icon(Icons.stop, size: 28),
          label: const Text('Stop Ride', style: TextStyle(fontSize: 18)),
        );
      case RecordingState.saving:
        return const Center(child: CircularProgressIndicator());
      case RecordingState.error:
        return ElevatedButton.icon(
          onPressed: () => _start(context),
          icon: const Icon(Icons.refresh, size: 28),
          label: Text(
            provider.error ?? 'Error - Tap to retry',
            style: const TextStyle(fontSize: 16),
            overflow: TextOverflow.ellipsis,
          ),
        );
    }
  }
}
