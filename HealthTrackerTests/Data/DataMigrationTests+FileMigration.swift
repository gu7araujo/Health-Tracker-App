//
//  DataMigrationTests+FileMigration.swift
//  HealthTrackerTests
//

@testable import HealthTracker

/// The three file migrations, as `@Test` arguments. Kept nonisolated so the macro can build the
/// argument list; the main-actor `DataMigration` keys are read inside the test body.
enum FileMigration: CaseIterable {
    case duration, mealItems, intensity

    @MainActor var key: String {
        switch self {
        case .duration: DataMigration.durationMigrationKey
        case .mealItems: DataMigration.mealItemsMigrationKey
        case .intensity: DataMigration.workoutIntensityMigrationKey
        }
    }

    /// The format its successful re-save names in the log ("Re-saved 1 day(s) with <format>").
    var reSavedFormat: String {
        switch self {
        case .duration: "new duration format"
        case .mealItems: "new meal items format"
        case .intensity: "workout intensity field"
        }
    }

    /// Runs only this migration, as `DataMigration.run()` would after the backup.
    @MainActor func run(on migration: DataMigration) {
        switch self {
        case .duration: migration.migrateWorkoutDurations()
        case .mealItems: migration.migrateMealItems()
        case .intensity: migration.migrateWorkoutIntensities()
        }
    }
}
