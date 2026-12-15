import 'package:intl/intl.dart';

class FormatUtils {
  /// The numeric part of a distance, without its unit.
  ///
  /// Split from [distanceUnit] so a hero stat can render the number at 28pt and
  /// the unit at 12pt. [formatDistance] is the two joined, which keeps the
  /// rounding rule in exactly one place.
  static String distanceValue(double meters) => meters < 1000
      ? meters.toStringAsFixed(0)
      : (meters / 1000).toStringAsFixed(2);

  static String distanceUnit(double meters) => meters < 1000 ? 'm' : 'km';

  static String formatDistance(double meters) =>
      '${distanceValue(meters)} ${distanceUnit(meters)}';

  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m ${seconds}s';
    }
    if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }
    return '${seconds}s';
  }

  /// Hero stats and ride cards: `2h 05m` reads as a duration at a glance, which
  /// the seconds in [formatDuration] actively prevent at 28pt.
  static String formatDurationShort(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);

    if (hours > 0) return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    if (minutes > 0) return '${minutes}m';
    return '${duration.inSeconds}s';
  }

  /// The live recording timer: a clock, not a sentence, so the width is stable
  /// and it can be read at a glance on a tank mount.
  static String formatDurationClock(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');

    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  /// Chart x-axis. Shorter than [formatDurationClock] because four of these have
  /// to fit under a 300px plot.
  static String formatElapsedAxis(Duration duration) {
    final hours = duration.inHours;
    if (hours > 0) {
      return '$hours:${duration.inMinutes.remainder(60).toString().padLeft(2, '0')}';
    }
    return '${duration.inMinutes}m';
  }

  static String formatSpeed(double kmh) {
    return '${kmh.toStringAsFixed(1)} km/h';
  }

  static String formatElevation(double meters) {
    return '${meters.toStringAsFixed(0)} m';
  }

  static String formatDateTime(DateTime dateTime) {
    return DateFormat('MMM d, yyyy HH:mm').format(dateTime);
  }

  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm:ss').format(dateTime);
  }

  static String formatDate(DateTime dateTime) {
    return DateFormat('MMM d, yyyy').format(dateTime);
  }

  /// "Updated 3 h ago" for the stale-cache banner, which is actionable in a way
  /// an absolute timestamp is not.
  ///
  /// [now] is injectable so this is testable without real waits, matching how
  /// SyncProvider takes its clock.
  static String formatRelative(DateTime when, {DateTime? now}) {
    final delta = (now ?? DateTime.now()).difference(when);

    if (delta.inMinutes < 1) return 'just now';
    if (delta.inMinutes < 60) return '${delta.inMinutes} min ago';
    if (delta.inHours < 24) return '${delta.inHours} h ago';
    if (delta.inDays < 7) return '${delta.inDays} d ago';
    return formatDate(when);
  }
}
