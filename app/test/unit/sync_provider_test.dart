import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/presentation/providers/sync_provider.dart';

import 'package:ride_journal/domain/entities/ride.dart';

import '../mocks.dart';

Ride _pendingRide() => Ride(
      id: 'r1',
      name: 'Pending Ride',
      distanceMeters: 1000,
      duration: const Duration(minutes: 10),
      avgSpeedKmh: 6,
      maxSpeedKmh: 12,
      elevationGainMeters: 0,
      startTime: DateTime(2026, 8, 3, 9),
      endTime: DateTime(2026, 8, 3, 9, 10),
      routePoints: const [],
      updatedAt: DateTime(2026, 8, 3, 9, 10),
    );

void main() {
  group('SyncProvider change signalling', () {
    late MockRideRepository repo;
    late SyncProvider provider;

    setUp(() => repo = MockRideRepository());
    tearDown(() => provider.dispose());

    test('signing in bumps accountVersion, not dataVersion', () async {
      provider = SyncProvider(repo, observeLifecycle: false);
      final beforeAccount = provider.accountVersion;
      final beforeData = provider.dataVersion;

      await provider.onSignedIn('user-1');

      // bindToUser may have just wiped another account's data, so the list has
      // to start over — which is a different instruction from "an upload
      // changed something, merge it", and conflating the two is why signing in
      // used to bump the data counter for no reason.
      expect(provider.accountVersion, greaterThan(beforeAccount));
      expect(provider.dataVersion, beforeData);
    });

    test('a push that changed nothing leaves dataVersion alone', () async {
      provider = SyncProvider(repo, observeLifecycle: false);
      await provider.onSignedIn('user-1');
      final settled = provider.dataVersion;

      await provider.sync(force: true);

      expect(provider.dataVersion, settled);
    });

    test('a push that uploaded rides bumps dataVersion', () async {
      provider = SyncProvider(repo, observeLifecycle: false);
      await provider.onSignedIn('user-1');
      final settled = provider.dataVersion;
      repo.nextSyncOutcome = const SyncOutcome(pushed: 2);

      await provider.sync(force: true);

      expect(provider.dataVersion, settled + 1);
    });

    test('signing out bumps accountVersion', () async {
      provider = SyncProvider(repo, observeLifecycle: false);
      await provider.onSignedIn('user-1');
      final settled = provider.accountVersion;

      await provider.onSignedOut();

      expect(provider.accountVersion, greaterThan(settled));
    });
  });

  group('SyncProvider sign-out vs session expiry', () {
    late MockRideRepository repo;
    late SyncProvider provider;

    setUp(() async {
      repo = MockRideRepository();
      provider = SyncProvider(repo, observeLifecycle: false);
      await provider.onSignedIn('user-1');
      // Queued and never accepted, so the outbox holds the only copy.
      await repo.saveRide(_pendingRide());
    });

    tearDown(() => provider.dispose());

    test('a deliberate sign-out wipes everything, outbox included', () async {
      await provider.onSignedOut();

      expect(repo.clearedAll, isTrue);
      expect(await repo.pendingRideCount(), 0);
    });

    test('an expired session keeps rides that were never uploaded', () async {
      // Involuntary, so the outbox survives: those rides exist nowhere else,
      // and the same account almost always signs back in on this device. Only
      // the caches go, since they are server data this session can no longer
      // prove it may hold.
      await provider.onSessionExpired();

      expect(repo.clearedAll, isFalse);
      expect(repo.clearedCaches, isTrue);
      expect(await repo.pendingRideCount(), 1);
      // The owner marker survives, so signing back in keeps them — while a
      // different account still trips the wipe inside bindToUser.
      expect(repo.boundUserId, 'user-1');
    });

    test('an expired session stops lifecycle triggers until re-auth', () async {
      await provider.onSessionExpired();
      repo.pushCallCount = 0;

      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();

      expect(repo.pushCallCount, 0);
    });
  });

  group('SyncProvider reconnect trigger', () {
    late MockRideRepository repo;
    late SyncProvider provider;
    late StreamController<void> reconnects;
    late DateTime clock;

    setUp(() {
      repo = MockRideRepository();
      reconnects = StreamController<void>.broadcast();
      clock = DateTime(2026, 8, 26, 12);
      provider = SyncProvider(
        repo,
        observeLifecycle: false,
        now: () => clock,
        onConnectivityRestored: reconnects.stream,
      );
    });

    tearDown(() async {
      provider.dispose();
      await reconnects.close();
    });

    test('a reconnect syncs where a resume at the same moment would not',
        () async {
      await provider.onSignedIn('user-1');
      repo.pushCallCount = 0;
      clock = clock.add(const Duration(seconds: 6));

      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(repo.pushCallCount, 0, reason: '6s is inside the 60s resume window');

      reconnects.add(null);
      await pumpEventQueue();
      expect(repo.pushCallCount, 1,
          reason: 'but outside the 5s reconnect window — retrying a sync that '
              'failed while offline is the whole point');
    });

    test('a reconnect before sign-in stays quiet', () async {
      reconnects.add(null);
      await pumpEventQueue();

      expect(repo.pushCallCount, 0);
    });
  });

  group('SyncProvider lifecycle triggers', () {
    late MockRideRepository repo;
    late SyncProvider provider;
    late DateTime clock;

    setUp(() async {
      repo = MockRideRepository();
      clock = DateTime(2026, 8, 26, 12);
      provider = SyncProvider(
        repo,
        observeLifecycle: false,
        now: () => clock,
      );
      // onSignedIn binds the account and burns one forced sync of its own.
      await provider.onSignedIn('user-1');
      repo.pushCallCount = 0;
    });

    tearDown(() => provider.dispose());

    test('backgrounding uploads before the OS can suspend us', () async {
      clock = clock.add(const Duration(seconds: 10));

      provider.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();

      expect(repo.pushCallCount, 1);
    });

    test('detaching uploads too', () async {
      clock = clock.add(const Duration(seconds: 10));

      provider.didChangeAppLifecycleState(AppLifecycleState.detached);
      await pumpEventQueue();

      expect(repo.pushCallCount, 1);
    });

    test('the hidden-then-paused double-fire only syncs once', () async {
      clock = clock.add(const Duration(seconds: 10));

      provider.didChangeAppLifecycleState(AppLifecycleState.hidden);
      await pumpEventQueue();
      provider.didChangeAppLifecycleState(AppLifecycleState.paused);
      await pumpEventQueue();

      expect(repo.pushCallCount, 1);
    });

    test('inactive is not a going-away signal', () async {
      clock = clock.add(const Duration(seconds: 10));

      provider.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await pumpEventQueue();

      expect(repo.pushCallCount, 0);
    });

    test('a resume keeps the longer 60s window', () async {
      clock = clock.add(const Duration(seconds: 10));

      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(repo.pushCallCount, 0, reason: '10s is inside the resume window');

      clock = clock.add(const Duration(seconds: 61));
      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(repo.pushCallCount, 1);
    });
  });
}
