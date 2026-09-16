import 'package:hive/hive.dart';
import 'package:ride_journal/core/error/exceptions.dart';

/// Which account the local ride data belongs to, and when it was last pushed.
///
/// The owner marker lives in Hive rather than secure storage because it has to be
/// readable before auth resolves and has to survive alongside the outbox —
/// including the case where the app was killed before `logout()` ran.
///
/// The pull cursor that used to live here is gone: nothing is pulled any more,
/// so there is no high-water mark to keep.
class SyncLocalDataSource {
  static const String boxName = 'sync_meta';
  static const String _ownerKey = 'rides_owner_user_id';

  final Box<dynamic> _box;

  SyncLocalDataSource(this._box);

  Future<String?> getRidesOwnerUserId() async => _box.get(_ownerKey) as String?;

  Future<void> saveRidesOwnerUserId(String userId) async =>
      _box.put(_ownerKey, userId);

  /// Per-user key, so signing in as a different account cannot inherit the
  /// previous one's push history.
  Future<DateTime?> getLastPushAt(String userId) async {
    try {
      final stored = _box.get(_lastPushKey(userId)) as String?;
      return stored == null ? null : DateTime.parse(stored);
    } catch (e) {
      throw DatabaseException('Failed to read last push time: $e');
    }
  }

  Future<void> saveLastPushAt(String userId, DateTime pushedAt) async {
    try {
      await _box.put(_lastPushKey(userId), pushedAt.toUtc().toIso8601String());
    } catch (e) {
      throw DatabaseException('Failed to save last push time: $e');
    }
  }

  Future<void> clearLastPushAt(String userId) async =>
      _box.delete(_lastPushKey(userId));

  /// Clears everything except the store schema version, which describes the
  /// shape of the boxes on disk rather than any one account's data — wiping it
  /// would make the next launch re-run a migration against boxes that are
  /// already in the new shape.
  Future<void> clear() async {
    final version = _box.get('ride_store_schema_version');
    await _box.clear();
    if (version != null) await _box.put('ride_store_schema_version', version);
  }

  static String _lastPushKey(String userId) => 'last_push_at:$userId';
}
