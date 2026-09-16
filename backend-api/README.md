# Ride Journal — Backend API

C# .NET 9 REST API for the Ride Journal motorcycle ride tracker. Provides
authentication, ride CRUD, background ride evaluation, user profiles, and social
features over MongoDB.

> Setup, running and debugging: [DEVELOPMENT.md](../DEVELOPMENT.md).
> Docker images and deployment: [PRODUCTION.md](../PRODUCTION.md).
> Endpoints are documented by Swagger UI at `/swagger` when running in Development.

## Architecture

```
src/
├── RideJournal.Domain         # Entities, enums, repository interfaces
├── RideJournal.Application    # CQRS (MediatR), DTOs, validators, mapping
├── RideJournal.Infrastructure # MongoDB repos, JWT, BCrypt, Google auth
└── RideJournal.API            # Controllers, middleware, Swagger, DI setup

tests/
└── RideJournal.Tests          # Unit + integration tests
```

`Program.cs` wires the layers together, creates MongoDB indexes at startup, and
serves the bundled Flutter web app from `wwwroot` with an SPA fallback that still
returns a real 404 for unknown `/api/*` routes.

## Ride upload contract

Clients keep an outbox: a ride is written locally, then uploaded. There is no
pull — the ride list is a paginated read, not a mirror kept in local storage.

- `POST /api/rides` is **idempotent** on the client-generated id: replaying one
  you own returns `200` with the stored ride, so an upload retried after an
  ambiguous timeout converges instead of duplicating. A duplicate id owned by
  someone else is `409`.
- `DELETE /api/rides/{id}` **soft-deletes** (sets `deletedAt`), so a client that
  still has the ride cached cannot re-create it, and is idempotent (`204` when
  already deleted). Every read filters tombstones out.
- `PUT /api/rides/{id}` writes only name and visibility. A whole-document
  replace would revert whatever the evaluation worker wrote concurrently.
- **`updatedAt`** is the _client's_ logical version, on the device clock;
  **`serverUpdatedAt`** is stamped by the repository on every write. Clients send
  UTC (`...Z`); sending local time with no offset made the server read it as
  `Unspecified`.
- Caps: 200k route points per ride, 64 MB body. One ride bounds a request now
  that the batched sync is gone — but one ride is not small, so any reverse
  proxy in front of this needs its body limit raised (nginx defaults to 1 MB and
  a 3 h recording is ~1.6 MB).

## Ride lists

`GET /api/rides`, `/api/rides/feed` and `/api/rides/user/{id}/public` return
`PagedResult<RideSummaryDto>` — `{ items, hasMore }`, with `skip`/`limit` query
parameters clamped to at most 100.

`RideSummaryDto` carries **no route points**. Lists are read through a Mongo
projection that excludes both point arrays, so a page never pulls a track off
disk; `GET /api/rides/{id}` is what returns the full ride. The projection is an
inclusion list derived by reflection from the read model, because an exclusion
list breaks the deserialiser the moment a new field is added to `Ride`.

## Ride evaluation

A `BackgroundService` normalizes and re-measures every ride whose `EvaluatedAt`
is null — which includes every ride written before the feature, so it backfills
with no separate migration. Uploads do not wait for it: normalizing a
200k-point track is real work, and the numbers the device computed stand in
until the server's land.

1. **Normalize** — reject teleports and spikes, smooth altitude with a centred
   moving average, and derive cumulative distance, segment speed, grade and
   moving state per point. The raw track is never overwritten; normalized points
   are stored alongside it, so a change to the normalizer can be re-run from
   source.
2. **Evaluate** — distance, total/moving/stopped time, elevation gain and loss,
   and an average speed over *moving* time. Also a route outline: the track
   simplified to at most 64 vertices, projected with a cos(latitude) scale and
   normalized into a 0..100 box, emitted as SVG path data of a few hundred bytes
   so it can ride along on every list row.

Claims are `FindOneAndUpdate`, so the attempt counter *is* the claim: two
instances cannot take the same ride, and one that keeps throwing is given up on
rather than retried forever. Passes are sequential on purpose — each ride holds
a whole track in memory. Thresholds live in `RideEvaluationConstants`; the
worker is configurable under `RideEvaluation` and can be switched off without a
redeploy.

## Share links

`POST /api/rides/{id}/share` issues a revocable capability token (idempotent, so
a link already sent keeps working), `DELETE` revokes it, and
`GET /api/rides/shared/{token}` reads the ride anonymously.

The token is **independent of visibility**: sending a ride to one person must not
also publish it to the followers feed. An unknown token and a revoked one both
answer `404`, so they cannot be told apart. Its index is *partial*, not sparse —
sparse only skips documents where the field is absent, and the driver writes an
explicit null, so sparse+unique collided on every ride without a link.

`GET /ride/{token}` redirects to the web app's fragment route, so links minted
today survive a later move to path-based routing.

## Database

Databases by environment: `ride_journal_dev` (local), `ride_journal_test` (CI),
`ride_journal` (production). Indexes are created on API startup; there is no
migration framework.

> Field names in MongoDB are **PascalCase** — no camelCase element convention is
> registered, so the driver uses the C# property names verbatim (`UserId`, `StartTime`,
> `RoutePoints`, …). Only `_id` is remapped. The JSON API is camelCase; the database
> is not. A camelCase query silently matches nothing.
