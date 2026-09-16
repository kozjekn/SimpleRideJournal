import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:ride_journal/core/network/api_client.dart';
import 'package:ride_journal/core/services/connectivity_service.dart';
import 'package:ride_journal/core/services/location_service.dart';
import 'package:ride_journal/core/services/screen_wake_service.dart';
import 'package:ride_journal/data/datasources/local/active_ride_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/auth_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_cache_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_outbox_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_store_migration.dart';
import 'package:ride_journal/data/datasources/local/sync_local_data_source.dart';
import 'package:ride_journal/data/datasources/remote/auth_remote_data_source.dart';
import 'package:ride_journal/data/datasources/remote/ride_remote_data_source.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/route_point_model.dart';
import 'package:ride_journal/data/repositories/auth_repository_impl.dart';
import 'package:ride_journal/data/repositories/ride_repository_impl.dart';
import 'package:ride_journal/domain/repositories/auth_repository.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';
import 'package:ride_journal/domain/usecases/delete_ride.dart';
import 'package:ride_journal/domain/usecases/get_outbox_rides.dart';
import 'package:ride_journal/domain/usecases/get_pending_ride_count.dart';
import 'package:ride_journal/domain/usecases/get_ride_detail.dart';
import 'package:ride_journal/domain/usecases/get_ride_page.dart';
import 'package:ride_journal/domain/usecases/save_ride.dart';
import 'package:ride_journal/domain/usecases/push_outbox.dart';
import 'package:ride_journal/domain/usecases/share_ride.dart';
import 'package:ride_journal/domain/usecases/update_ride_meta.dart';
import 'package:ride_journal/data/datasources/remote/user_remote_data_source.dart';
import 'package:ride_journal/presentation/providers/auth_provider.dart';
import 'package:ride_journal/presentation/providers/feed_provider.dart';
import 'package:ride_journal/presentation/providers/record_ride_provider.dart';
import 'package:ride_journal/presentation/providers/ride_detail_provider.dart';
import 'package:ride_journal/presentation/providers/ride_list_provider.dart';
import 'package:ride_journal/presentation/providers/shared_ride_provider.dart';
import 'package:ride_journal/presentation/providers/sync_provider.dart';
import 'package:ride_journal/presentation/providers/user_profile_provider.dart';
import 'package:ride_journal/presentation/providers/user_search_provider.dart';
import 'package:ride_journal/presentation/widgets/web_recording_notice.dart';

final GetIt sl = GetIt.instance;

Future<void> configureDependencies() async {
  // Hive initialization
  await Hive.initFlutter();

  // Kept registered permanently, and used only by RideStoreMigration: the legacy
  // `rides` box holds typeId 0 and 1 frames and cannot be opened without them.
  // Never reuse either id — Hive resolves adapters by typeId with no class
  // check, so a different class on an occupied id hands the old bytes to the
  // wrong reader, at box-open, before any of our code runs.
  Hive.registerAdapter(RideAdapter());
  Hive.registerAdapter(RoutePointAdapter());

  // Untyped boxes: Hive handles String/int/bool/List/Map natively, so these need
  // no adapters and no schema migration.
  final syncMetaBox = await Hive.openBox<dynamic>(SyncLocalDataSource.boxName);
  final outboxRidesBox =
      await Hive.openBox<dynamic>(RideOutboxLocalDataSourceImpl.ridesBoxName);
  final outboxOpsBox =
      await Hive.openBox<dynamic>(RideOutboxLocalDataSourceImpl.opsBoxName);
  final cacheSummaryBox =
      await Hive.openBox<dynamic>(RideCacheLocalDataSourceImpl.summariesBoxName);
  final cacheDetailBox =
      await Hive.openBox<dynamic>(RideCacheLocalDataSourceImpl.detailsBoxName);
  final activeRideBox =
      await Hive.openBox<dynamic>(ActiveRideLocalDataSourceImpl.boxName);
  final prefsBox = await Hive.openBox<dynamic>(WebRecordingNotice.boxName);

  WebRecordingNotice.bindBox(prefsBox);

  // Awaited, and before any data source is registered: after this the legacy box
  // is gone and every unpushed ride lives in the outbox. main() already awaits
  // configureDependencies(), so nothing can read a half-migrated store.
  await RideStoreMigration.run(
    syncMetaBox: syncMetaBox,
    outboxRidesBox: outboxRidesBox,
    outboxOpsBox: outboxOpsBox,
  );

  // Core
  sl.registerLazySingleton<ApiClient>(() => ApiClient());

  // Data sources
  sl.registerLazySingleton<AuthLocalDataSource>(() => AuthLocalDataSource());
  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSource(sl<ApiClient>()),
  );
  sl.registerLazySingleton<RideOutboxLocalDataSource>(
    () => RideOutboxLocalDataSourceImpl(outboxRidesBox, outboxOpsBox),
  );
  sl.registerLazySingleton<RideCacheLocalDataSource>(
    () => RideCacheLocalDataSourceImpl(cacheSummaryBox, cacheDetailBox),
  );
  sl.registerLazySingleton<SyncLocalDataSource>(
    () => SyncLocalDataSource(syncMetaBox),
  );
  sl.registerLazySingleton<ActiveRideLocalDataSource>(
    () => ActiveRideLocalDataSourceImpl(activeRideBox),
  );
  sl.registerLazySingleton<RideRemoteDataSource>(
    () => RideRemoteDataSourceImpl(sl<ApiClient>()),
  );
  sl.registerLazySingleton<UserRemoteDataSource>(
    () => UserRemoteDataSource(sl<ApiClient>()),
  );

  // Repositories
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(
      remoteDataSource: sl<AuthRemoteDataSource>(),
      localDataSource: sl<AuthLocalDataSource>(),
      apiClient: sl<ApiClient>(),
    ),
  );
  sl.registerLazySingleton<RideRepository>(
    () => RideRepositoryImpl(
      outbox: sl<RideOutboxLocalDataSource>(),
      cache: sl<RideCacheLocalDataSource>(),
      remote: sl<RideRemoteDataSource>(),
      syncMeta: sl<SyncLocalDataSource>(),
      // A callback rather than an AuthRepository dependency, so the ride data
      // layer does not depend on auth.
      currentUserId: () async =>
          (await sl<AuthLocalDataSource>().getUser())?.id,
    ),
  );

  // Use cases
  sl.registerLazySingleton(() => GetRidePage(sl<RideRepository>()));
  sl.registerLazySingleton(() => GetOutboxRides(sl<RideRepository>()));
  sl.registerLazySingleton(() => GetRideDetail(sl<RideRepository>()));
  sl.registerLazySingleton(() => SaveRide(sl<RideRepository>()));
  sl.registerLazySingleton(() => DeleteRide(sl<RideRepository>()));
  sl.registerLazySingleton(() => UpdateRideMeta(sl<RideRepository>()));
  sl.registerLazySingleton(() => PushOutbox(sl<RideRepository>()));
  sl.registerLazySingleton(() => ShareRide(sl<RideRepository>()));
  sl.registerLazySingleton(() => GetPendingRideCount(sl<RideRepository>()));

  // Services
  sl.registerLazySingleton<LocationService>(() => LocationServiceImpl());
  sl.registerLazySingleton<ScreenWakeService>(() => ScreenWakeServiceImpl());
  sl.registerLazySingleton<ConnectivityService>(() => ConnectivityServiceImpl());

  // Providers
  sl.registerFactory(
    () => AuthProvider(sl<AuthRepository>(), sl<ApiClient>()),
  );
  sl.registerFactory(
    () => RideListProvider(
      getRidePage: sl<GetRidePage>(),
      getOutboxRides: sl<GetOutboxRides>(),
      deleteRide: sl<DeleteRide>(),
      pushOutbox: sl<PushOutbox>(),
    ),
  );
  sl.registerFactory(
    () => RideDetailProvider(
      getRideDetail: sl<GetRideDetail>(),
      updateRideMeta: sl<UpdateRideMeta>(),
    ),
  );
  sl.registerFactory(
    () => RecordRideProvider(
      saveRide: sl<SaveRide>(),
      locationService: sl<LocationService>(),
      screenWakeService: sl<ScreenWakeService>(),
      activeRideStore: sl<ActiveRideLocalDataSource>(),
    ),
  );
  sl.registerFactory(() => SyncProvider(
        sl<RideRepository>(),
        onConnectivityRestored: sl<ConnectivityService>().onRestored,
      ));
  sl.registerFactory(() => SharedRideProvider(sl<ShareRide>()));
  sl.registerFactory(() => FeedProvider(sl<RideRemoteDataSource>()));
  sl.registerFactory(() => UserSearchProvider(sl<UserRemoteDataSource>()));
  sl.registerFactory(() => UserProfileProvider(sl<UserRemoteDataSource>()));
}
