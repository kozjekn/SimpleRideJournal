import 'package:ride_journal/domain/entities/paged_result.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';

/// Where a read was actually answered from. The UI needs this to tell "your
/// rides" apart from "the rides we had saved before you lost signal".
enum RideSource {
  /// Recorded on this device and not yet accepted by the server.
  outbox,

  /// Fresh from the server.
  server,

  /// The disposable local cache, because the server could not be reached.
  cache,
}

class RidePageResult {
  final PagedResult<RideSummary> page;
  final RideSource source;

  /// Set when [source] is [RideSource.cache] because the server was unreachable.
  /// The list is usable, just not current — a banner, not an error screen.
  final String? error;

  const RidePageResult({
    required this.page,
    required this.source,
    this.error,
  });
}

class RideDetailResult {
  final Ride? ride;
  final RideSource source;
  final String? error;

  const RideDetailResult({
    required this.ride,
    required this.source,
    this.error,
  });
}
