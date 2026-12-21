# Data Layer

Adapts persistence and platform services to the domain: raw I/O, orchestration, DTOs, one-time migrations, and cross-cutting infrastructure.

## Storage

- All persistence goes through `LocalDataSourceProtocol`; the default implementation is `ICloudDriveDataSource`.
- The file lives at `<ubiquityContainer>/Documents/HealthTrackerData.json`, falling back to local `Documents/HealthTrackerData.json` when iCloud is unavailable. Once iCloud is available, a load that reads the iCloud file merges the local file's days into it (iCloud's day wins a date clash, as in `DataMigration.merging`) and, only after that save writes and while iCloud is still available, renames the local file to `HealthTrackerData.local-<hash>.json`, which no load reads, so what the merge dropped survives and nothing merges twice.
- `NSFileCoordinator` guards concurrent file access.
- Decode failures never crash: `ICloudDriveDataSource.load()` skips each day it cannot decode (a file that isn't a container loads as empty). Before `save` replaces a file that wouldn't come back the same from a load and save (`DayDataContainer.decodesLosslessly`: a day that fails to decode, a key a newer version wrote, a clamped value; also a legacy shape the migrations rewrite, which loses nothing), it copies the file to `HealthTrackerData.unreadable-<hash>.json`, named from its bytes so no copy overwrites another, and writes nothing if the copy fails. After a load that couldn't read the file (a read or coordination error), `save` writes nothing until a later load completes without a read or coordination error, and the file migrations stay pending (`lastLoadCouldNotRead`).
- The legacy `UserDefaults` store (`UserDefaultsDataSource`, read once by the iCloud migration through `LegacyDataSource`) also skips each day it cannot decode; the migration then keeps that store instead of clearing it.

## Notifications

- `UNUserNotificationCenter` is reached only from `Services/NotificationService.swift` and its seam, `Services/UserNotificationCentering.swift`.
- Every type and extension in a file that calls the center is declared `nonisolated`: the app defaults to MainActor isolation, and the center's synchronous calls (`removeAllPendingNotificationRequests()` and its siblings) stall the UI from the main actor. `scripts/fitness/notification-center-isolation.sh` enforces it.

## Data Migrations

Existing users' JSON files, on disk and in iCloud, must keep loading after every release, with no data lost and no crash on launch.

- A change to the persisted JSON shape (renaming, removing or retyping a field, changing an encoding format, restructuring `DayData`/`Meal`/`Workout`/`Mood` or `DayDataContainer`) needs a decision: a migration in `Migration/DataMigration.swift`, decode-time healing at the entity (`Domain/AGENTS.md` rule_2), or a stated reason why old files still load.
- A migration follows the existing pattern: a private function guarded by its own `UserDefaults` completion flag, called from `migrateIfNeeded()`, with the tests rule_4 lists.
- `scripts/fitness/persisted-shape-guard.sh` warns in pre-push and on PRs when a persisted type's shape changes without `Data/Migration/` or `DataMigrationTests` changing. Answer it with a migration, or say in the PR why none is needed.

## Rules

Type-Driven Design — encode business rules and guarantees in the type system.

<rule_1>
**DOMAIN BOUNDARIES & TYPE PLACEMENT** — strong domain types inside, weak primitives at the edges.
- The domain owns strongly-typed values (`DayData`, `Meal`, `Workout`, `Mood`); this layer speaks JSON strings/numbers for serialisation.
- Parse at the boundary: JSON → domain types on the way in, domain types → JSON on the way out.
- Domain invariants then hold by construction — they survive even if a boundary check is later removed.
</rule_1>

<rule_2>
**MAKE IMPOSSIBLE STATES UNREPRESENTABLE**
- Model outcomes with exhaustive enums carrying associated values; give each error an actionable recovery path.
- Never force-unwrap in production.
</rule_2>

<rule_3>
**PARSE, DON'T VALIDATE** — types carry proof of validation.
- Build validation-carrying types instead of re-checking raw values at each use.
- A parsed value cannot be constructed without satisfying its invariant, so validation can never be skipped or displaced.
</rule_3>

<rule_4>
**PERSISTENCE & TRANSFORMATION TESTS** — every non-trivial data-layer behaviour earns a focused unit test.
- Each `DataSource`: happy-path load, happy-path save, missing-file/empty-store default, and ≥1 error path (corrupt data, permission denied).
- `HealthDataRepository`: `loadAllDays`, `save`, `dayData(for:)`, plus edges (empty store, unknown date).
- Each migration in `Migration/DataMigration.swift`: already-migrated no-op, successful migration, source-absent.
- Back tests with in-memory fakes of `LocalDataSourceProtocol` — never real `UserDefaults`/files — so they stay fast and parallel-safe.
- `await` async persistence in `async` tests; no `XCTestExpectation`.
</rule_4>
