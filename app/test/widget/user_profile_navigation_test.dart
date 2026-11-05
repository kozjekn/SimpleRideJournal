import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/core/network/api_client.dart';
import 'package:ride_journal/core/theme/app_theme.dart';
import 'package:ride_journal/data/datasources/remote/user_remote_data_source.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/domain/entities/user.dart';
import 'package:ride_journal/domain/repositories/auth_repository.dart';
import 'package:ride_journal/presentation/pages/user_profile_page.dart';
import 'package:ride_journal/presentation/pages/user_search_page.dart';
import 'package:ride_journal/presentation/providers/auth_provider.dart';
import 'package:ride_journal/presentation/providers/user_profile_provider.dart';
import 'package:ride_journal/presentation/providers/user_search_provider.dart';

/// Routes by path so one adapter can serve a whole search-then-open journey:
/// the search hit, the profile behind it, and the two follower lists the page
/// loads on open.
class _UsersApiAdapter implements HttpClientAdapter {
  _UsersApiAdapter({
    required this.profile,
    this.followers = const [],
    this.otherProfiles = const {},
  });

  /// The rider the search finds, and the profile behind the first tap.
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> followers;

  /// Profiles reachable by drilling further in, keyed by user id.
  final Map<String, Map<String, dynamic>> otherProfiles;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final Object body;

    if (path.contains('/search')) {
      body = [
        {
          'id': profile['id'],
          'displayName': profile['displayName'],
          'isFollowing': profile['isFollowing'],
        }
      ];
    } else if (path.endsWith('/followers')) {
      body = followers;
    } else if (path.endsWith('/following')) {
      body = const <Map<String, dynamic>>[];
    } else {
      body = otherProfiles[path.split('/').last] ?? profile;
    }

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

/// AuthProvider only ever supplies `user?.id` here, to decide whether a profile
/// is your own. Signed out is the honest default and keeps Follow on screen.
class _StubAuthRepository implements AuthRepository {
  @override
  Future<User> register({
    required String email,
    required String password,
    required String displayName,
  }) => throw UnimplementedError();

  @override
  Future<User> login({required String email, required String password}) =>
      throw UnimplementedError();

  @override
  Future<User> googleSignIn() => throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<User?> getCurrentUser() async => null;

  @override
  Future<bool> isAuthenticated() async => false;
}

void main() {
  Map<String, dynamic> profileJson({
    String id = 'u2',
    String displayName = 'Ada Lovelace',
    bool isFollowing = false,
    int followerCount = 12,
  }) =>
      {
        'id': id,
        'displayName': displayName,
        // Absent for anyone but yourself — the server withholds it.
        'email': null,
        'followerCount': followerCount,
        'followingCount': 3,
        'isFollowing': isFollowing,
        'createdAt': '2026-01-01T00:00:00.000Z',
      };

  void register({
    required Map<String, dynamic> profile,
    List<Map<String, dynamic>> followers = const [],
    Map<String, Map<String, dynamic>> otherProfiles = const {},
  }) {
    final apiClient = ApiClient(
      dio: Dio()
        ..httpClientAdapter = _UsersApiAdapter(
          profile: profile,
          followers: followers,
          otherProfiles: otherProfiles,
        ),
      secureStorage: const FlutterSecureStorage(),
    );
    final source = UserRemoteDataSource(apiClient);

    sl
      ..registerLazySingleton<ApiClient>(() => apiClient)
      ..registerLazySingleton<UserRemoteDataSource>(() => source)
      ..registerFactory(() => UserSearchProvider(source))
      ..registerFactory(() => UserProfileProvider(source))
      ..registerFactory(
        () => AuthProvider(_StubAuthRepository(), apiClient),
      );
  }

  // ApiClient reads the access token from secure storage on every request. With
  // no plugin behind the channel the read never completes under fake async, so
  // every screen would sit on a spinner forever and say nothing about the code
  // under test.
  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
    sl.reset();
  });

  Widget app() => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => sl<AuthProvider>()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          // Exactly how HomePage mounts the tab: the profile provider lives in
          // the *other* tab's subtree, never above this route.
          home: ChangeNotifierProvider(
            create: (_) => sl<UserSearchProvider>(),
            child: const UserSearchPage(),
          ),
        ),
      );

  Future<void> searchAndTap(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField), 'ada');
    // Past the 400ms debounce in UserSearchPage.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  testWidgets('opening a search result shows the profile, not a blank screen',
      (tester) async {
    // The regression: the page was pushed in a bare MaterialPageRoute, so its
    // provider lookup threw from build() and Flutter painted an ErrorWidget —
    // a white screen with nothing on it and no way to go back to a working one.
    register(profile: profileJson());

    await tester.pumpWidget(app());
    await searchAndTap(tester, 'Ada Lovelace');

    expect(find.byType(UserProfilePage), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('a profile you already follow offers to unfollow',
      (tester) async {
    register(profile: profileJson(isFollowing: true));

    await tester.pumpWidget(app());
    await searchAndTap(tester, 'Ada Lovelace');

    expect(find.text('Unfollow'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('another rider\'s email is never shown', (tester) async {
    register(profile: profileJson());

    await tester.pumpWidget(app());
    await searchAndTap(tester, 'Ada Lovelace');

    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets('drilling into a follower opens their profile too',
      (tester) async {
    // The same defect existed a second time, on the follower rows — reachable
    // even from the Profile tab, where the provider *is* in scope one level up.
    register(
      profile: profileJson(),
      followers: [
        {'userId': 'u3', 'displayName': 'Grace Hopper'},
      ],
      otherProfiles: {
        'u3': profileJson(
          id: 'u3',
          displayName: 'Grace Hopper',
          followerCount: 7,
        ),
      },
    );

    await tester.pumpWidget(app());
    await searchAndTap(tester, 'Ada Lovelace');

    await tester.tap(find.text('Grace Hopper'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Grace's own numbers, so this is her profile and not Ada's still on screen.
    expect(find.text('7'), findsOneWidget);
    expect(find.text('12'), findsNothing);
  });
}
