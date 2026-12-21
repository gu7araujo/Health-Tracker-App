# Domain Layer

The business core: strongly-typed entities, the abstractions the outer layers depend on, and single-responsibility use cases. Owns the health-status rules. No SwiftUI or persistence framework leaks in here — except the small UI affordances (`localizedName`, `color`) some entities expose for the Presentation layer.

## Health Status

`DayData.status` (`Entities/DayData.swift`) is the app's core rule and the only home of its tiers and thresholds: read them there, and change a threshold there and in its boundary tests rather than copying it. Two choices the code shows only by omission: `Meal.Satisfaction` never affects the rating (only meal size counts), and no workout total is a poor signal on its own.

## Rules

Type-Driven Design — encode invariants in types so they hold by construction (mirrors `Data/AGENTS.md`, from the other side of the boundary).

<rule_1>
**PARSE, DON'T VALIDATE** — `RecordedDayData`'s failable init is the only way to make one, so an empty day is unrepresentable downstream. Repository and use cases traffic in `RecordedDayData`, never raw `DayData`, so the guarantee can't be bypassed.
</rule_1>

<rule_2>
**TOLERANT DECODE AT THE ENTITY** — `Meal` and `Workout` carry custom `Codable` inits that upgrade legacy shapes in place: `Meal` reads a legacy single `description` when `items` is absent; `Workout.Intensity` defaults to `.medium` when missing; `Workout.Duration` maps the old enum raw values (0–6) to real minutes. This is per-field, decode-time healing — distinct from the one-time file migration in `Data/Migration/`. Any change to a persisted entity's shape lands here first; read the **Data Migrations** policy in `Data/AGENTS.md` before touching it.
</rule_2>

<rule_3>
Domain owns no frameworks: depend on the `Protocols/` abstractions, not concrete services. Keep framework types (UserNotifications, persistence) behind those protocols; where the domain needs a platform concept, model a plain domain mirror (as the notification types do) rather than importing the framework. Enforced by SwiftLint rule `domain_no_ui_frameworks`, whose `excluded` pattern in `.swiftlint.yml` allowlists the files carrying the UI affordances.
</rule_3>

<rule_4>
**DOMAIN TESTS** — every entity computation and use case earns a focused unit test.
- `DayData`: each status tier and its boundaries (the thresholds in `DayData.status`), plus the CRUD/move ops.
- Entities: round-trip `Codable` including each legacy-decode path in rule 2.
- Use cases: drive them against protocol fakes (never real services), asserting the delegated calls; `await` async use cases directly — no `XCTestExpectation`.
</rule_4>
