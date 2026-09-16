# TODO

## Features

### Recording & ride data

- [ ] Improve elevation data
  - The server now smooths GPS altitude and applies a noise floor before summing
    gain, which removes most of the phantom climb. Real accuracy still needs a
    reference: elevation API(https://github.com/Jorl17/open-elevation)
- [ ] Ride photos — attach photos to rides
- [ ] **Kill-proof tracking** — surviving a process kill needs a second
      FlutterEngine in a standalone service (`flutter_background_geolocation` or
      hand-rolled)
- [ ] Add feature to to show user in which direction he is facing during ride recording

### Sharing & socialß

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

- [x] When Start Ride is opened, load map and Start Ride button only once the
      current location is known
- [ ] Search for user broken
  - [ ] Check feed
    - The feed returns bare `RideSummaryDto` with no rider attached, so entries
      can't show who rode them — unrelated to the search cast bug, still open
  - [x] Check profile page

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
