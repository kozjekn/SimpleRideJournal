import 'package:dio/dio.dart';
import 'package:ride_journal/core/network/api_client.dart';
import 'package:ride_journal/core/network/api_exceptions.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_summary_model.dart';
import 'package:ride_journal/data/models/visibility_codec.dart';
import 'package:ride_journal/domain/entities/paged_result.dart';
import 'package:ride_journal/domain/entities/ride.dart';

/// A ride's public share link.
class ShareLink {
  final String token;
  final String url;

  const ShareLink({required this.token, required this.url});
}

abstract class RideRemoteDataSource {
  /// One page of the caller's own rides, newest first and points-free.
  Future<PagedResult<RideSummaryModel>> getMyRides({int skip, int limit});

  /// The full ride including its track. Null on 404.
  Future<RideModel?> getRideById(String id);

  /// Create-or-return.
  ///
  /// Idempotent on the client-generated id, so a retry after an ambiguous
  /// timeout converges rather than duplicating. Returns what the server actually
  /// stored, so the caller can seed its cache without a second request.
  Future<RideModel> createRide(RideModel ride);

  /// Rename / visibility change.
  Future<RideModel> patchRide(
    String id, {
    String? name,
    RideVisibility? visibility,
  });

  Future<void> deleteRide(String id);

  Future<PagedResult<RideSummaryModel>> getFeed({int skip, int limit});
  Future<PagedResult<RideSummaryModel>> getPublicRides(
    String userId, {
    int skip,
    int limit,
  });

  Future<ShareLink> createShareLink(String rideId);
  Future<void> revokeShareLink(String rideId);

  /// Reads a shared ride with no credentials at all. Null on 404.
  Future<RideModel?> getSharedRide(String token);
}

class RideRemoteDataSourceImpl implements RideRemoteDataSource {
  /// A 3 h recording at 1 Hz is ~11k points (~1.6 MB) and an all-day tour
  /// several times that. The client's global 30 s receive timeout would kill
  /// such an upload part-way through, every time, on a slow connection.
  static const Duration _largeBodyTimeout = Duration(minutes: 2);

  final ApiClient _apiClient;

  RideRemoteDataSourceImpl(this._apiClient);

  @override
  Future<PagedResult<RideSummaryModel>> getMyRides({
    int skip = 0,
    int limit = 20,
  }) async {
    try {
      // skip/limit, not page/pageSize: those are the names the controller binds,
      // and getting them wrong is silent — the server just serves page one every
      // time.
      final response = await _apiClient.dio.get(
        '/api/rides',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      return _parsePage(response.data, requestedLimit: limit);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<RideModel?> getRideById(String id) async {
    try {
      final response = await _apiClient.dio.get('/api/rides/$id');
      return RideModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<RideModel> createRide(RideModel ride) async {
    try {
      final response = await _apiClient.dio.post(
        '/api/rides',
        data: ride.toJson(),
        options: Options(
          sendTimeout: _largeBodyTimeout,
          receiveTimeout: _largeBodyTimeout,
        ),
      );
      return RideModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<RideModel> patchRide(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    try {
      // Only the fields that actually changed, so a rename cannot also
      // rewrite visibility back to whatever this device last saw.
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name;
      if (visibility != null) body['visibility'] = visibilityToString(visibility);

      final response = await _apiClient.dio.put('/api/rides/$id', data: body);
      return RideModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> deleteRide(String id) async {
    try {
      await _apiClient.dio.delete('/api/rides/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<PagedResult<RideSummaryModel>> getFeed({
    int skip = 0,
    int limit = 20,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        '/api/rides/feed',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      return _parsePage(response.data, requestedLimit: limit);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<PagedResult<RideSummaryModel>> getPublicRides(
    String userId, {
    int skip = 0,
    int limit = 20,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        '/api/rides/user/$userId/public',
        queryParameters: {'skip': skip, 'limit': limit},
      );
      return _parsePage(response.data, requestedLimit: limit);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<ShareLink> createShareLink(String rideId) async {
    try {
      final response = await _apiClient.dio.post('/api/rides/$rideId/share');
      final data = response.data as Map<String, dynamic>;
      return ShareLink(
        token: data['token'] as String,
        url: data['url'] as String,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<void> revokeShareLink(String rideId) async {
    try {
      await _apiClient.dio.delete('/api/rides/$rideId/share');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  @override
  Future<RideModel?> getSharedRide(String token) async {
    try {
      final response = await _apiClient.dio.get(
        '/api/rides/shared/$token',
        // A stale token in secure storage would otherwise be attached, 401, and
        // trigger a refresh and a session-expired signal — so a share link would
        // fail for anyone who had ever signed in on this browser, and only for
        // them.
        options: Options(extra: const {ApiClient.skipAuthExtra: true}),
      );
      return RideModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw ApiException.fromDioError(e);
    }
  }

  /// Parses a paged envelope, tolerating a bare list.
  ///
  /// Null-safe throughout: the previous parser read a key that did not exist and
  /// cast null to List, throwing a TypeError that escaped the DioException catch
  /// entirely and surfaced as an unhandled crash.
  static PagedResult<RideSummaryModel> _parsePage(
    dynamic data, {
    required int requestedLimit,
  }) {
    if (data is List) {
      final items = data
          .whereType<Map<String, dynamic>>()
          .map(RideSummaryModel.fromJson)
          .toList();
      return PagedResult(
        items: items,
        hasMore: items.length >= requestedLimit,
      );
    }

    final map = data as Map<String, dynamic>? ?? const {};
    final items = (map['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RideSummaryModel.fromJson)
        .toList();

    return PagedResult(
      items: items,
      // Falls back to the length heuristic rather than silently ending the list
      // if the key is ever missing or renamed.
      hasMore: map['hasMore'] as bool? ?? items.length >= requestedLimit,
    );
  }
}
