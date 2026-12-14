//
//  DataMigrationTests+ICloudMerge.swift
//  HealthTrackerTests
//
//  migrateToICloudDrive() against an iCloud file another device already wrote (#254),
//  and against a legacy store holding a day that fails to decode (#255).
//

import Foundation
@testable import HealthTracker
import Testing

extension DataMigrationTests {
    /// Midnight of the fixture day in the runner's time zone.
    private var dayStart: Date {
        Calendar.current.startOfDay(for: TestDataBuilder.fixedDate)
    }

    @Test("Legacy days merge into the days already in iCloud, and the iCloud day wins a date clash")
    func migrateToICloudDrive_mergesIntoExistingCloudDays() throws {
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))
        // Same calendar day, an hour later
        let clashingLegacyDay = try #require(
            TestDataBuilder.makeRecordedPoorDay(date: dayStart.addingTimeInterval(3600))
        )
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

    @Test("When iCloud already holds every legacy date, nothing is saved and the migration completes")
    func migrateToICloudDrive_skipsSave_whenEveryLegacyDayClashes() throws {
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(TestDataBuilder.makeRecordedPoorDay(date: dayStart.addingTimeInterval(3600)))]
        let cloud = MockLocalDataSource()
        cloud.loadResult = try [#require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))]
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
        let legacy = MockLocalDataSource()
        legacy.loadResult = try [#require(TestDataBuilder.makeRecordedPoorDay(date: dayStart.addingTimeInterval(3600)))]
        legacy.skippedDayCountResult = 1
        let cloud = MockLocalDataSource()
        cloud.loadResult = try [#require(TestDataBuilder.makeRecordedOptimalDay(date: dayStart))]
        let flags = MockMigrationFlagStore()

        makeMigration(legacy: legacy, cloud: cloud, flags: flags).migrateToICloudDrive()

        #expect(cloud.saveCalledWith == nil)
        #expect(!flags.clearLegacyStoreCalled)
        #expect(flags.isDone(DataMigration.iCloudMigrationKey))
    }
}
