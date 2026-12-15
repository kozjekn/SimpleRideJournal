# Ride Journal — App

Flutter client for the Ride Journal motorcycle ride tracker. Records GPS-tracked
rides, queues them in Hive until the .NET 9 backend accepts them, and displays them
with detailed stats and map views.

> Setup, running and debugging: [DEVELOPMENT.md](../DEVELOPMENT.md).
> Release builds: [PRODUCTION.md](../PRODUCTION.md).

## Architecture

- **Clean Architecture** — domain, data, and presentation layers
- **State Management** — Provider (ChangeNotifier)
- **Dependency Injection** — get_it + injectable
- **Local Storage** — Hive (NoSQL key-value store)
- **Remote API** — Dio HTTP client with JWT auth interceptor and auto token refresh
- **Secure Storage** — flutter_secure_storage for tokens
- **Maps** — OpenStreetMap via flutter_map
- **Charts** — fl_chart (speed and elevation over time)
- **GPS** — geolocator with background tracking (foreground service on Android, background modes on iOS)

## Project Structure

```
lib/
├── core/
│   ├── config/         # Environment configuration (compile-time --dart-define)
│   ├── error/          # Custom exceptions
│   ├── network/        # API client (Dio), API exceptions
│   ├── services/       # Location service
│   ├── theme/          # App theme
│   ├── routing/        # Route names and the public share-link route
│   └── utils/          # Distance/speed/elevation calculators, chart series,
│                       #   route outline encode + parse, formatting
├── data/
│   ├── datasources/
│   │   ├── local/      # Ride outbox + disposable cache (Hive), secure auth storage
│   │   └── remote/     # Auth, rides, users API data sources
│   ├── models/         # Ride/RoutePoint models with Hive adapters + JSON serialization
│   └── repositories/   # Auth and ride repository implementations
├── di/                 # Dependency injection (get_it)
├── domain/
│   ├── entities/       # Ride, RideSummary, RoutePoint, User, AuthToken, UserProfile
│   ├── repositories/   # Abstract repository interfaces
│   └── usecases/       # GetRidePage, GetRideDetail, SaveRide, PushOutbox, ShareRide, etc.
├── presentation/
│   ├── pages/          # Auth (login, register), home, feed, search, profile, ride pages
│   ├── providers/      # Auth, feed, ride list, record ride, user search/profile providers
│   └── widgets/        # Reusable widgets (ride card, stat tile)
└── main.dart
```

## Local storage

Hive holds two different things, and the difference matters:

| Box | Holds | If it is lost |
| --- | ----- | ------------- |
| `outbox_rides` | Rides this device recorded that the server has not accepted | **The ride is gone.** There is no other copy |
| `outbox_ops` | Renames, visibility changes and deletes not yet replayed | The change is gone; the ride is not |
| `cache_rides` | Ride list rows fetched from the server | Nothing — refetched |
| `cache_ride_details` | Full rides the user actually opened, LRU-capped at 20 | Nothing — refetched |
| `active_ride` | The recording in progress, appended in chunks | The unfinished ride |

The list is served by the server's paginated endpoint with outbox rides pinned
on top; the caches only exist so the app still shows something with no
connection. Queued ops are re-applied over every fetched page, or an optimistic
rename would visibly revert when the next fetch brought the old name back.

A one-time migration (`ride_store_migration.dart`) converts the pre-outbox
`rides` box: unsent rides move to the outbox, the rest are dropped because the
server has them. It writes its version key only on success, so a partial run
retries safely on the next launch.

> Never reuse Hive typeId 0 or 1. Hive resolves adapters by id with no class
> check, so a different class on an occupied id hands the old bytes to the wrong
> reader — at box-open, before any app code runs. `RideAdapter` and
> `RoutePointAdapter` stay registered purely so the legacy box can be migrated.

## Platform Configuration

Application id / bundle id is `dev.kozjek.ride` on every platform.

### Android

- `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `FOREGROUND_SERVICE`,
  `FOREGROUND_SERVICE_LOCATION`, `WAKE_LOCK`, `POST_NOTIFICATIONS`
- Screen-off tracking works via geolocator's `foregroundServiceType="location"`
  service, started while the app is visible. `ACCESS_BACKGROUND_LOCATION` is
  deliberately **not** declared: it isn't needed for this model, it triggers a
  Play Store policy review, and it makes Android 11+ silently discard the runtime
  location request.
- `WAKE_LOCK` is required — the foreground service acquires a `PARTIAL_WAKE_LOCK`
  and the plugin does not declare the permission itself.
- The foreground-service notification is always silent and minimized; geolocator
  hardcodes `IMPORTANCE_NONE` on its channel.

### iOS

- `NSLocationWhenInUseUsageDescription` plus `UIBackgroundModes: location`. "When
  In Use" is sufficient for screen-locked tracking started in the foreground;
  "Always" is not needed, so the `NSLocationAlways*` keys are not declared.

### Web / PWA

**A PWA cannot track with the screen off.** No browser API can read GPS while the
document is hidden: service workers have no `navigator.geolocation` at all, and
Background Sync / Periodic Background Sync are Chromium-only, absent from Safari,
and run in the worker regardless. The app holds a Screen Wake Lock while recording
and says so in the UI; that is the entire mitigation.

- Geolocation and Screen Wake Lock both require a **secure context**.
  `http://localhost` qualifies; a LAN IP over plain HTTP does not.
- On an **installed iOS PWA below iOS 18.4** the wake lock is a silent no-op
  (Apple bug). The recording UI reports the verified lock state, so it says
  "Can't keep your screen awake on this device" rather than claiming success.

### Process kill

Neither native platform survives a process kill (swipe-away, OS/OEM kill). An
in-progress recording is flushed to a separate append-only Hive box every 10
points / 15 seconds and on every backgrounding, so a kill costs seconds rather
than the whole ride; the ride list then offers Resume / Save as-is / Discard.
