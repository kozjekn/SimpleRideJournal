import 'package:hive/hive.dart';
import 'package:ride_journal/core/error/exceptions.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_summary_model.dart';
import 'package:ride_journal/domain/entities/ride.dart';

/// A disposable local copy of what the server has already accepted, so the app
/// still shows something useful with no connection.
///
/// Everything here can be thrown away and refetched, which is what separates it
/// from the outbox: losing the cache costs a round trip, losing the outbox
/// loses a ride.
abstract class RideCacheLocalDataSource {
  /// Newest first, matching the server's ordering.
  Future<List<RideSummaryModel>> getSummaries();
  Future<void> upsertSummary(RideSummaryModel row);
  Future<void> upsertSummaries(List<RideSummaryModel> rows);
  Future<void> patchSummary(
    String id, {
    String? name,
    RideVisibility? visibility,
  });
  Future<void> removeSummary(String id);

  /// Rebuilds from [rows] instead of merging, so a ride deleted on another
  /// device stops appearing offline. Only ever called from pull-to-refresh.
  Future<void> replaceSummaries(List<RideSummaryModel> rows);

  Future<void> trimSummaries({int keep});

  Future<RideModel?> getDetail(String id);
  Future<void> putDetail(RideModel ride);
  Future<void> patchDetail(
    String id, {
    String? name,
    RideVisibility? visibility,
  });
  Future<void> removeDetail(String id);
  Future<void> trimDetails({int keep});

  Future<void> clear();
}

class RideCacheLocalDataSourceImpl implements RideCacheLocalDataSource {
  static const String summariesBoxName = 'cache_rides';
  static const String detailsBoxName = 'cache_ride_details';

  /// A summary row is a few hundred bytes, so this is generous. It exists to
  /// stop a rider with thousands of rides accumulating all of them by scrolling.
  static const int defaultSummaryCap = 300;

  /// Details are the expensive ones: a 3 h ride is ~1.6 MB, so twenty of them is
  /// already tens of megabytes of local storage.
  static const int defaultDetailCap = 20;

  final Box<dynamic> _summaryBox;
  final Box<dynamic> _detailBox;

  RideCacheLocalDataSourceImpl(this._summaryBox, this._detailBox);

  @override
  Future<List<RideSummaryModel>> getSummaries() async {
    try {
      final rows = _summaryBox.values
          .whereType<Map<dynamic, dynamic>>()
          .map(RideSummaryModel.fromMap)
          .toList();
      rows.sort((a, b) => b.startTime.compareTo(a.startTime));
      return rows;
    } catch (e) {
      throw DatabaseException('Failed to read cached rides: $e');
    }
  }

  @override
  Future<void> upsertSummary(RideSummaryModel row) async =>
      _summaryBox.put(row.id, row.toMap());

  @override
  Future<void> upsertSummaries(List<RideSummaryModel> rows) async {
    await _summaryBox.putAll({for (final row in rows) row.id: row.toMap()});
  }

  @override
  Future<void> patchSummary(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final raw = _summaryBox.get(id);
    if (raw is! Map<dynamic, dynamic>) return;
    final row = RideSummaryModel.fromMap(raw);
    await _summaryBox.put(
      id,
      RideSummaryModel.fromEntity(
        row.toEntity().copyWith(name: name, visibility: visibility),
      ).toMap(),
    );
  }

  @override
  Future<void> removeSummary(String id) async => _summaryBox.delete(id);

  @override
  Future<void> replaceSummaries(List<RideSummaryModel> rows) async {
    await _summaryBox.clear();
    await upsertSummaries(rows);
  }

  @override
  Future<void> trimSummaries({int keep = defaultSummaryCap}) async {
    final rows = await getSummaries();
    if (rows.length <= keep) return;
    await _summaryBox.deleteAll(rows.skip(keep).map((r) => r.id));
  }

  @override
  Future<RideModel?> getDetail(String id) async {
    try {
      final raw = _detailBox.get(id);
      if (raw is! Map<dynamic, dynamic>) return null;

      // Touch on read, so the trim below evicts by least-recently-opened rather
      // than by when the ride was first fetched.
      await _detailBox.put(id, {
        'ride': raw['ride'],
        'openedAt': DateTime.now().millisecondsSinceEpoch,
      });

      return RideModel.fromMap(raw['ride'] as Map<dynamic, dynamic>);
    } catch (e) {
      throw DatabaseException('Failed to read cached ride $id: $e');
    }
  }

  @override
  Future<void> putDetail(RideModel ride) async => _detailBox.put(ride.id, {
    'ride': ride.toMap(),
    'openedAt': DateTime.now().millisecondsSinceEpoch,
  });

  @override
  Future<void> patchDetail(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final raw = _detailBox.get(id);
    if (raw is! Map<dynamic, dynamic>) return;
    final ride = RideModel.fromMap(raw['ride'] as Map<dynamic, dynamic>);
    await _detailBox.put(id, {
      'ride': RideModel.fromEntity(
        ride.toEntity().copyWith(name: name, visibility: visibility),
      ).toMap(),
      'openedAt': raw['openedAt'],
    });
  }

  @override
  Future<void> removeDetail(String id) async => _detailBox.delete(id);

  @override
  Future<void> trimDetails({int keep = defaultDetailCap}) async {
    final entries = <MapEntry<String, int>>[];
    for (final key in _detailBox.keys.whereType<String>()) {
      final raw = _detailBox.get(key);
      if (raw is! Map<dynamic, dynamic>) continue;
      entries.add(MapEntry(key, (raw['openedAt'] as num?)?.toInt() ?? 0));
    }
    if (entries.length <= keep) return;

    // Least recently opened first.
    entries.sort((a, b) => a.value.compareTo(b.value));
    await _detailBox.deleteAll(
      entries.take(entries.length - keep).map((e) => e.key),
    );

    // Hive boxes are append-only until compaction, so deleting a 1.6 MB entry
    // reclaims nothing on its own — the file just keeps growing.
    await _detailBox.compact();
  }

  @override
  Future<void> clear() async {
    await _summaryBox.clear();
    await _detailBox.clear();
    await _detailBox.compact();
  }
}
