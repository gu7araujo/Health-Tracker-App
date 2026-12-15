//
//  DataMigrationTests+ICloudMerge.swift
//  HealthTrackerTests
//
//  migrateToICloudDrive() against an iCloud file another device already wrote (#254),
//  and against a legacy store holding a day that fails to decode (#255).
//  A date clash keeps the legacy day's entries iCloud's day lacks (#277).
//

import Foundation
@testable import HealthTracker
import Testing

extension DataMigrationTests {
    /// Midnight of the fixture day in the runner's time zone.
    private var dayStart: Date {
        Calendar.current.startOfDay(for: TestDataBuilder.fixedDate)
    }

    /// The same entries as `day`, an hour later on the same calendar day: what a retried migration
    /// finds when its earlier save did write.
    private func sameEntries(as day: RecordedDayData) throws -> RecordedDayData {
        let data = day.dayData
        return try #require(RecordedDayData(DayData(
            date: data.date.addingTimeInterval(3600),
            meals: data.meals,
            workouts: data.workouts,
            water: data.water,
            mood: data.mood
        )))
    }

    @Test("Legacy days merge into the days already in iCloud, and a clashing day iCloud already holds adds nothing")
    func migrateToICloudDrive_mergesIntoExistingCloudDays() throws {
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))
        let clashingLegacyDay = try sameEntries(as: cloudDay)
        let legacyOnlyDay = try #require(
            TestDataBuilder.makeRecordedModerateDay(date: dayStart.addingTimeInterval(86400))
        )
        let legacy = MockLocalDataSource()
        legacy.loadResult = [clashingLegacyDay, legacyOnlyDay]
        let cloud = MockLocalDataSource()
        cloud.loadResult = [cloudDay]
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith == [cloudDay, legacyOnlyDay])
        #expect(flags.clearLegacyStoreCalled)
        #expect(flags.isDone(DataMigration.iCloudMigrationKey))
    }

    @Test("When iCloud already holds every legacy entry, nothing is saved and the migration completes")
    func migrateToICloudDrive_skipsSave_whenEveryLegacyDayClashes() throws {
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [sameEntries(as: cloudDay)]
        let cloud = MockLocalDataSource()
        cloud.loadResult = [cloudDay]
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith == nil)
        #expect(flags.clearLegacyStoreCalled)
        #expect(flags.isDone(DataMigration.iCloudMigrationKey))
    }

    @Test("When the iCloud save doesn't write, the legacy store is kept for a retry")
    func migrateToICloudDrive_keepsLegacyStore_whenSaveWritesNothing() throws {
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(TestDataBuilder.makeRecordedPoorDay(date: dayStart))]
        let cloud = MockLocalDataSource()
        cloud.saveResult = false
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith != nil)
        #expect(!flags.clearLegacyStoreCalled)
        #expect(!flags.isDone(DataMigration.iCloudMigrationKey))
    }

    @Test("A legacy day that fails to decode doesn't lose the good ones, and the legacy store is kept")
    func migrateToICloudDrive_migratesGoodDays_andKeepsLegacyStore_whenADayFailsToDecode() throws {
        let goodDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))
        let legacy = MockLocalDataSource()
        legacy.loadResult = [goodDay]
        legacy.skippedDayCountResult = 1
        let cloud = MockLocalDataSource()
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith == [goodDay])
        #expect(!flags.clearLegacyStoreCalled)
        #expect(flags.isDone(DataMigration.iCloudMigrationKey))
    }

    @Test("The legacy store is kept for its undecodable days even when iCloud already holds every good one")
    func migrateToICloudDrive_keepsLegacyStore_whenADayFailsToDecode_andEveryGoodDayClashes() throws {
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [sameEntries(as: cloudDay)]
        legacy.skippedDayCountResult = 1
        let cloud = MockLocalDataSource()
        cloud.loadResult = [cloudDay]
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith == nil)
        #expect(!flags.clearLegacyStoreCalled)
        #expect(flags.isDone(DataMigration.iCloudMigrationKey))
    }

    @Test("A date clash keeps the legacy day's meals and workouts that iCloud's day lacks")
    func migrateToICloudDrive_keepsLegacyEntries_onDateClash() throws {
        let breakfast = Meal(description: "Breakfast")
        let lunch = Meal(description: "Lunch")
        let run = Workout(description: "Run")
        let walk = Workout(description: "Walk")
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(RecordedDayData(DayData(
            date: dayStart.addingTimeInterval(3600),
            meals: [breakfast, lunch],
            workouts: [run]
        )))]
        let cloud = MockLocalDataSource()
        cloud.loadResult = try [#require(RecordedDayData(DayData(date: dayStart, meals: [lunch], workouts: [walk])))]
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        let saved = try #require(cloud.saveCalledWith?.first?.dayData)
        #expect(saved.meals == [lunch, breakfast])
        #expect(saved.workouts == [walk, run])
        #expect(saved.date == dayStart)
        #expect(flags.clearLegacyStoreCalled)
    }

    @Test("A date clash fills water and mood from the legacy day when iCloud's day has none")
    func migrateToICloudDrive_fillsWaterAndMood_onDateClash() throws {
        let lunch = Meal(description: "Lunch")
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(RecordedDayData(DayData(date: dayStart, water: 1.5, mood: .good)))]
        let cloud = MockLocalDataSource()
        cloud.loadResult = try [#require(RecordedDayData(DayData(date: dayStart, meals: [lunch])))]

        makeMigration(legacy: legacy, cloud: cloud).migrateToICloudDrive()

        let saved = try #require(cloud.saveCalledWith?.first?.dayData)
        #expect(saved == DayData(date: dayStart, meals: [lunch], water: 1.5, mood: .good))
    }

    @Test("A date clash keeps iCloud's water and mood over the legacy day's")
    func migrateToICloudDrive_keepsCloudWaterAndMood_onDateClash() throws {
        let breakfast = Meal(description: "Breakfast")
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(RecordedDayData(DayData(
            date: dayStart,
            meals: [breakfast],
            water: 1.5,
            mood: .good
        )))]
        let cloud = MockLocalDataSource()
        cloud.loadResult = try [#require(RecordedDayData(DayData(date: dayStart, water: 0.5, mood: .sad)))]

        makeMigration(legacy: legacy, cloud: cloud).migrateToICloudDrive()

        let saved = try #require(cloud.saveCalledWith?.first?.dayData)
        #expect(saved == DayData(date: dayStart, meals: [breakfast], water: 0.5, mood: .sad))
    }
}
