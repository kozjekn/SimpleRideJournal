# TODO

## Features

### Recording & ride data

- [ ] **Add pagination when loading my rides**
  - `GET /api/rides` returns every ride with all route points inline and has no
    pagination
- [ ] Additional information on ride
  - [ ] Move time
  - [ ] Stopped time
  - [ ] Total time
  - [ ] Elevation Gain and remove elevation
  - [ ] Remove start and end time
  - [ ] Remove number of points
- [ ] When recording ride display time recorded at the bottom
- [ ] Add backend evaluation for summary data (eg. distance, avg speed etc.)
  - Simple calculation on the frontend(as it is now), then enhanced evaluation on the backend
    where elevation is updated, points are normalized etc. this would contain two pipes firstly one to normalize points (TBD on how to do that) and add real elevation data (https://github.com/Jorl17/open-elevation) and second pipe that returns summary information (elevation gain, avg speed etc.)
- [ ] Ride graphs
  - [ ] Speed over time
  - [ ] Elevation over time
- [ ] Improve elevation data
  - GPS altitude is unreliable; integrate a barometer or an elevation API
- [ ] Ride photos — attach photos to rides
- [ ] **Kill-proof tracking** — surviving a process kill needs a second
      FlutterEngine in a standalone service (`flutter_background_geolocation` or
      hand-rolled)
- [ ] Add ride image, similar to Strava where it shows outline of full ride path, TBD if map can be shown alternatively just draw the path from points and show that.

### Sharing & social

- [ ] Share ride
- [ ] Ride export — GPX/KML
- [ ] Push notifications — notify when followed users post new rides

### Sync

- [ ] Connectivity-triggered sync — sync currently retries on app resume, save and
      pull-to-refresh; a `connectivity_plus` listener would retry the moment the
      network returns

### Settings

- [ ] User settings — units (km/mi), map style, recording interval

## Fixes

### App / UX

- [ ] When Start Ride is opened, load map and Start Ride button only once the
      current location is known
- [ ] Full screen map close button is too far to the left
- [ ] Search for user broken
  - [ ] Check feed
  - [ ] Check profile page

### Release & signing

- [ ] **Android release signing is unconfigured** — `app/android/app/build.gradle.kts`
      still assigns the _debug_ signing config to release builds, so artifacts are
      signed with the debug key and cannot be published. Create a keystore, reference
      it from a `key.properties` file and wire up a real `signingConfigs.release` —
      see [PRODUCTION.md → Android release](PRODUCTION.md#android-release)
- [ ] Register the release keystore's SHA-1 with the Android OAuth client, or Google
      Sign-In fails in release builds only — `keytool` command and client setup in
      [PRODUCTION.md → Google OAuth setup](PRODUCTION.md#google-oauth-setup)
- [ ] Deploy to Google Store

### Auth

- [ ] **iOS Google Sign-In will not return to the app** — `app/ios/Runner/Info.plist`
      has no `CFBundleURLTypes` entry for the reversed iOS client ID; the plist
      snippet is in
      [PRODUCTION.md → Platform specifics](PRODUCTION.md#4-platform-specifics)
- [ ] `GOOGLE_CLIENT_ID` is empty in the templates and in `appsettings.json`, so
      Google Sign-In is inactive until configured — full client-ID setup in
      [PRODUCTION.md → Google OAuth setup](PRODUCTION.md#google-oauth-setup)
- [ ] `Jwt__Secret` still ships as a placeholder in `appsettings.json` — must be
      replaced before deploying; how it is supplied to the container is in
      [PRODUCTION.md → Backend environment variables](PRODUCTION.md#backend--environment-variables)

### CI/CD

- [ ] Automatic deploy
  - There is no automated image build or deploy; the manual Docker build/push and
    compose steps to automate are in
    [PRODUCTION.md → Build and publish](PRODUCTION.md#build-and-publish)
- [ ] **There is no Flutter CI** — the workflow path filter only covers
      `backend-api/**`, so `flutter analyze` and `flutter test` run locally only

### Backend / database

- [ ] No migration framework — indexes are created at API startup and schema changes
      need one-off `mongosh` scripts, e.g. the
      [`ServerUpdatedAt` backfill](backend-api/README.md#migrating-an-existing-database)
