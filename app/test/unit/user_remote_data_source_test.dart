import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/network/api_client.dart';
import 'package:ride_journal/data/datasources/remote/user_remote_data_source.dart';

/// Answers every request with a canned JSON body, so the parsing can be tested
/// against the exact payloads the API sends.
class _CannedAdapter implements HttpClientAdapter {
  _CannedAdapter(this.body);

  final List<Map<String, dynamic>> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

UserRemoteDataSource _sourceReturning(List<Map<String, dynamic>> rows) {
  final dio = Dio()..httpClientAdapter = _CannedAdapter(rows);
  return UserRemoteDataSource(
    ApiClient(dio: dio, secureStorage: const FlutterSecureStorage()),
  );
}

void main() {
  // The reported bug: search returned riders and the app showed
  // "type 'Null' is not a subtype of type 'String' in type cast", because the
  // slim list payloads were being parsed as full profiles.
  group('UserRemoteDataSource list parsing', () {
    setUp(() {
      // ApiClient's interceptor reads the access token from secure storage,
      // which has no implementation under the test binding.
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('searchUsers parses a payload with no email or createdAt', () async {
      final source = _sourceReturning([
        {
          'id': 'u1',
          'displayName': 'Nejc',
          'profilePictureBase64': null,
          'isFollowing': true,
        },
      ]);

      final results = await source.searchUsers('nej');

      expect(results, hasLength(1));
      expect(results.single.id, 'u1');
      expect(results.single.displayName, 'Nejc');
      expect(results.single.isFollowing, isTrue);
    });

    test('getFollowers reads userId, which is what FollowDto sends', () async {
      // /followers and /following key the id as `userId`, not `id` — parsing
      // them with the search shape threw the identical cast error.
      final source = _sourceReturning([
        {
          'userId': 'u2',
          'displayName': 'Ana',
          'profilePictureBase64': null,
          'followedAt': '2026-01-02T03:04:05Z',
        },
      ]);

      final results = await source.getFollowers('u1');

      expect(results.single.id, 'u2');
      expect(results.single.displayName, 'Ana');
      // FollowDto carries no isFollowing; it must default rather than throw.
      expect(results.single.isFollowing, isFalse);
    });

    test('getFollowing survives a missing displayName', () async {
      final source = _sourceReturning([
        {'userId': 'u3'},
      ]);

      final results = await source.getFollowing('u1');

      expect(results.single.id, 'u3');
      expect(results.single.displayName, '');
    });
  });
}
