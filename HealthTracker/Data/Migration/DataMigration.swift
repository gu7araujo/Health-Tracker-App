//
//  DataMigration.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 02/07/26.
//

import Foundation

/// Abstraction over the small key/value flags that gate each one-time migration, plus the
/// legacy `UserDefaults` "store" cleanup. Lets `DataMigration` run against an in-memory
/// store in tests instead of the real `UserDefaults`.
protocol MigrationFlagStore {
    func isDone(_ key: String) -> Bool
    func markDone(_ key: String)
    /// Removes the legacy `UserDefaults` blob once its data has been migrated to iCloud.
    func clearLegacyStore()
}

extension UserDefaults: MigrationFlagStore {
    func isDone(_ key: String) -> Bool {
        bool(forKey: key)
    }

    func markDone(_ key: String) {
        set(true, forKey: key)
    }

    func clearLegacyStore() {
        removeObject(forKey: "store")
    }
}

/// Handles one-time data migrations.
/// Checks migration flags to ensure each migration runs only once.
///
/// Dependencies are injected so the flag-gated branches can be unit-tested with in-memory
/// fakes; `migrateIfNeeded()` wires the production defaults and is the app's entry point.
struct DataMigration {
    static let iCloudMigrationKey = "iCloudMigrationCompleted"
    static let durationMigrationKey = "workoutDurationMigrationCompleted"
    static let mealItemsMigrationKey = "mealItemsMigrationCompleted"
    static let workoutIntensityMigrationKey = "workoutIntensityMigrationCompleted"

    private let legacySource: LegacyDataSource
    private let cloudSource: LocalDataSourceProtocol
    private let flags: MigrationFlagStore
    private let backUp: @MainActor () -> Bool
    private let logger: LoggerProtocol

    init(
        legacySource: LegacyDataSource = UserDefaultsDataSource(),
        cloudSource: LocalDataSourceProtocol = ICloudDriveDataSource(),
        flags: MigrationFlagStore = UserDefaults.standard,
        backUp: @escaping @MainActor () -> Bool = ICloudDriveDataSource().backUpDataFile,
        logger: LoggerProtocol = LoggerFactory.dataLogger(category: "Data.Migration")
    ) {
        self.legacySource = legacySource
        self.cloudSource = cloudSource
        self.flags = flags
        self.backUp = backUp
        self.logger = logger
    }

    /// App entry point: runs all migrations with production dependencies.
    static func migrateIfNeeded() {
        DataMigration().run()
    }

    /// Runs all necessary migrations in sequence.
    /// Safe to call multiple times; each migration checks its own completion flag.
    /// Before any pending file-rewriting migration, takes a raw-bytes backup of the
    /// data file so the pre-migration state is always recoverable; if the backup
    /// fails, file migrations are skipped and retried on the next launch.
    func run() {
        migrateToICloudDrive()

        // Future migrations that rewrite the data file must OR their flag in here
        let fileMigrationsPending = !flags.isDone(Self.durationMigrationKey)
            || !flags.isDone(Self.mealItemsMigrationKey)
            || !flags.isDone(Self.workoutIntensityMigrationKey)

        if fileMigrationsPending {
            guard backUp() else {
                logger.error("Skipping data migrations: pre-migration backup failed; will retry next launch")
                return
            }
        }

        migrateWorkoutDurations()
        migrateMealItems()
        migrateWorkoutIntensities()
    }

    /// Migrates existing data from UserDefaults to iCloud Drive if not already done.
    /// - Safe to call multiple times; once it completes, later calls do nothing.
    /// - Empty day entries are automatically filtered out during the load (via `RecordedDayData` parsing).
    /// - Merges into the days already in iCloud. On a date clash, iCloud's day gains the legacy day's
    ///   meals and workouts whose ids it lacks, and its water or mood where it has none.
    /// - Cleans up old UserDefaults data only once iCloud holds every migrated day; otherwise retries next launch.
    /// - A legacy day that fails to decode is skipped, and the legacy store is kept so it isn't lost.
    func migrateToICloudDrive() {
        guard !flags.isDone(Self.iCloudMigrationKey) else {
            return
        }

        let (existingData, skippedDayCount) = legacySource.loadSkippingBadDays()

        // Only migrate if there's actual data to move
        guard !existingData.isEmpty else {
            flags.markDone(Self.iCloudMigrationKey)
            return
        }

        // Another device, or this one after a failed earlier attempt, may already have written days to
        // iCloud: keep them, and add only what the legacy store holds that they lack
        let (days, migratedCount) = Self.merging(existingData, into: cloudSource.load())
        if migratedCount > 0 {
            guard cloudSource.save(days) else {
                logger.error("Kept the legacy store: the iCloud save didn't write; will retry next launch")
                return
            }
        }

        // Clean up old UserDefaults data, unless it holds days that failed to decode
        if skippedDayCount > 0 {
            logger.error("Kept the legacy store: \(skippedDayCount) day(s) in it failed to decode")
        } else {
            flags.clearLegacyStore()
        }
        flags.markDone(Self.iCloudMigrationKey)

        logger.info("Successfully migrated \(migratedCount) day(s) to iCloud Drive")
    }

    /// `days` plus each of `incoming` on a date `days` lacks. On a date clash the day in `days` wins: it
    /// gains the incoming day's meals and workouts whose ids it lacks, and its water or mood where it has none.
    /// - Returns: The merged days, and how many incoming days added something.
    static func merging(
        _ incoming: [RecordedDayData], into days: [RecordedDayData]
    ) -> (days: [RecordedDayData], addedCount: Int) {
        var days = days
        var addedCount = 0
        for incomingDay in incoming {
            if let index = days.firstIndex(where: {
                Calendar.current.isDate($0.dayData.date, inSameDayAs: incomingDay.dayData.date)
            }) {
                // Never nil: the merge only adds to a day that is already recorded
                guard let merged = RecordedDayData(merging(incomingDay.dayData, into: days[index].dayData)),
                      merged != days[index] else { continue }
                days[index] = merged
            } else {
                days.append(incomingDay)
            }
            addedCount += 1
        }
        return (days, addedCount)
    }

    /// `existing` plus the incoming day's meals and workouts whose ids it lacks, and the incoming water
    /// or mood where `existing` has none.
    private static func merging(_ incoming: DayData, into existing: DayData) -> DayData {
        var day = existing
        let mealIDs = Set(existing.meals.map(\.id))
        day.meals += incoming.meals.filter { !mealIDs.contains($0.id) }
        let workoutIDs = Set(existing.workouts.map(\.id))
        day.workouts += incoming.workouts.filter { !workoutIDs.contains($0.id) }
        day.water = existing.water ?? incoming.water
        day.mood = existing.mood ?? incoming.mood
        return day
    }

    /// Migrates workout durations from old format to new format on disk.
    /// - Old format stored as single integers (enum raw values 0-6)
    /// - New format stores as {"minutes": X} dictionary
    /// - The Codable implementation automatically converts on load, this migration re-saves in new format
    /// - Safe to call multiple times; only runs once (controlled by flag)
    func migrateWorkoutDurations() {
        guard !flags.isDone(Self.durationMigrationKey) else {
            logger.debug("Workout duration migration already completed, skipping")
            return
        }

        logger.debug("Starting workout duration migration...")

        let allRecordedDays = cloudSource.load() // Codable automatically converts old format on load

        // Count workouts that were likely converted from old format
        var convertedCount = 0
        for recordedDay in allRecordedDays {
            for workout in recordedDay.dayData.workouts
                where [10, 15, 30, 40, 60, 90, 120].contains(workout.duration.minutes)
            {
                logger.debug("Loaded (auto-converted): '\(workout.description)' = \(workout.duration.minutes)min")
                convertedCount += 1
            }
        }
        if convertedCount > 0 {
            logger.debug("Auto-converted \(convertedCount) workout(s) during load")
        }

        // Re-save all data to persist the new format to disk
        // This ensures the JSON file is updated from old format (integers) to new format ({"minutes": X})
        reSave(allRecordedDays, with: "new duration format", markingDone: Self.durationMigrationKey)
    }

    /// Migrates meals from legacy single `description` string to `items` array on disk.
    /// - Old format stored `"description": "..."`
    /// - New format stores `"items": ["..."]`
    /// - The Codable implementation automatically converts on load, this migration re-saves in new format
    /// - Safe to call multiple times; only runs once (controlled by flag)
    func migrateMealItems() {
        guard !flags.isDone(Self.mealItemsMigrationKey) else {
            logger.debug("Meal items migration already completed, skipping")
            return
        }

        logger.debug("Starting meal items migration...")

        let allRecordedDays = cloudSource.load() // Codable automatically converts old format on load

        // Re-save all data to persist the new format to disk
        // This ensures the JSON file is updated from old format ("description") to new format ("items")
        reSave(allRecordedDays, with: "new meal items format", markingDone: Self.mealItemsMigrationKey)
    }

    /// Migrates workouts to persist the newly added `intensity` field on disk.
    /// - Old format had no `intensity` key
    /// - The Codable implementation defaults missing `intensity` to `.medium` on load; this
    ///   migration re-saves so the field is written to disk in the new format
    /// - Safe to call multiple times; only runs once (controlled by flag)
    func migrateWorkoutIntensities() {
        guard !flags.isDone(Self.workoutIntensityMigrationKey) else {
            logger.debug("Workout intensity migration already completed, skipping")
            return
        }

        logger.debug("Starting workout intensity migration...")

        let allRecordedDays = cloudSource.load() // Codable defaults missing intensity to .medium on load

        // Re-save all data to persist the new format to disk
        // This ensures the JSON file gains the `intensity` field for existing workouts
        reSave(allRecordedDays, with: "workout intensity field", markingDone: Self.workoutIntensityMigrationKey)
    }

    /// Re-saves the days in the current format, then marks the migration done. A save that doesn't
    /// write leaves it pending, so it runs again on the next launch.
    private func reSave(_ days: [RecordedDayData], with format: String, markingDone key: String) {
        if days.isEmpty {
            logger.debug("No data to migrate")
        } else if cloudSource.save(days) {
            logger.info("Re-saved \(days.count) day(s) with \(format)")
        } else {
            logger.error("Re-save didn't write; will retry next launch")
            return
        }
        flags.markDone(key)
    }
}
