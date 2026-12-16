//
//  ICloudDriveDataSourceTests+UnreadableFile.swift
//  HealthTrackerTests
//
//  Tests that a data file a save would lose data from is never saved over without a copy (#211, #259).
//

import Foundation
@testable import HealthTracker
import Testing

/// Data files that a save would lose data from: the first two load with days missing, the rest load
/// fully but hold data this version doesn't keep.
enum LossyDataFile: CaseIterable {
    /// Not JSON at all, so nothing decodes.
    case invalidJSON
    /// One day decodes and one doesn't.
    case oneUndecodableDay
    /// Every day decodes, but one has a key a newer app version wrote, which this version drops (#259).
    case newerVersionKey
    /// Every day decodes, but one workout's duration is outside 1–300, which `Workout.Duration` clamps (#259).
    case outOfRangeDuration
}

extension ICloudDriveDataSourceTests {
    /// Writes `file` as the data file, keeping `validDay` in it where the file has days. Returns the bytes written.
    @discardableResult
    private func write(_ file: LossyDataFile, keeping validDay: DayData, in directory: URL) throws -> Data {
        let data: Data
        switch file {
        case .invalidJSON:
            data = Data("{ this is not valid json !!!".utf8)
        case .oneUndecodableDay, .newerVersionKey, .outOfRangeDuration:
            // A second day, a poor one, carries what this version can't fully read
            let container = DayDataContainer(days: [
                validDay, TestDataBuilder.makePoorDay(date: TestDataBuilder.fixedDatePlusOne)
            ])
            var json = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(container)) as? [String: Any]
            )
            var days = try #require(json["days"] as? [[String: Any]])
            try #require(days.count == 2)
            var workouts = try #require(days[1]["workouts"] as? [[String: Any]])
            try #require(!workouts.isEmpty)
            switch file {
            case .newerVersionKey:
                days[1]["sleepHours"] = 7.5
            case .outOfRangeDuration:
                workouts[0]["duration"] = ["minutes": 500]
            case .oneUndecodableDay:
                // `Workout.Duration` cannot decode a non-integer
                workouts[0]["duration"] = 45.5
            case .invalidJSON:
                Issue.record("`.invalidJSON` has no days to edit")
            }
            days[1]["workouts"] = workouts
            json["days"] = days
            data = try JSONSerialization.data(withJSONObject: json)
        }
        try data.write(to: directory.appendingPathComponent("HealthTrackerData.json"))
        return data
    }

    /// The bytes of every `HealthTrackerData.unreadable-*.json` copy in `directory`.
    private func unreadableCopies(in directory: URL) throws -> Set<Data> {
        try Set(
            FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("HealthTrackerData.unreadable") }
                .map { try Data(contentsOf: $0) }
        )
    }

    @Test func load_skipsOnlyTheUndecodableDay() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let validDay = TestDataBuilder.makeOptimalDay()
        try write(.oneUndecodableDay, keeping: validDay, in: directory)

        #expect(dataSource.load().map(\.dayData) == [validDay])
    }

    @Test(arguments: LossyDataFile.allCases)
    func save_overLossyFile_keepsACopyOfItThenSaves(file: LossyDataFile) throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let originalBytes = try write(file, keeping: TestDataBuilder.makeOptimalDay(), in: directory)
        _ = dataSource.load()
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())

        dataSource.save([day])

        #expect(try unreadableCopies(in: directory) == [originalBytes])
        #expect(dataSource.load() == [day])
    }

    @Test func save_overTwoDifferentLossyFiles_keepsACopyOfEach() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        let firstBytes = try write(.invalidJSON, keeping: TestDataBuilder.makeOptimalDay(), in: directory)
        _ = dataSource.load()
        dataSource.save([day])
        let secondBytes = try write(.oneUndecodableDay, keeping: TestDataBuilder.makeOptimalDay(), in: directory)
        _ = dataSource.load()

        dataSource.save([day])

        #expect(try unreadableCopies(in: directory) == [firstBytes, secondBytes])
    }

    @Test func save_overCleanFile_keepsNoCopy() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        dataSource.save([day])
        _ = dataSource.load()

        dataSource.save([day])

        #expect(try unreadableCopies(in: directory).isEmpty)
    }

    @Test func save_overFileThatTurnedLossyAfterTheLoad_keepsACopyOfIt() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        dataSource.save([day])
        _ = dataSource.load()
        // Another device syncs in a file this one can't fully read
        let lossyBytes = try write(.oneUndecodableDay, keeping: TestDataBuilder.makeOptimalDay(), in: directory)

        dataSource.save([day])

        #expect(try unreadableCopies(in: directory) == [lossyBytes])
    }

    @Test(arguments: LossyDataFile.allCases)
    func save_overLossyFile_leavesItUntouchedWhenTheCopyFails(file: LossyDataFile) throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(
            logger: MockLogger(), directoryOverride: directory, fileManager: FailingCreateFileFileManager()
        )
        let originalBytes = try write(file, keeping: TestDataBuilder.makeOptimalDay(), in: directory)
        _ = dataSource.load()

        let wrote = try dataSource.save([#require(TestDataBuilder.makeRecordedOptimalDay())])

        #expect(!wrote)
        let dataFileURL = directory.appendingPathComponent("HealthTrackerData.json")
        #expect(try Data(contentsOf: dataFileURL) == originalBytes)
    }

    @Test func save_afterLoadCouldNotReadTheFile_leavesItUntouched() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let dataFileURL = directory.appendingPathComponent("HealthTrackerData.json")
        try dataSource.save([#require(TestDataBuilder.makeRecordedOptimalDay())])
        let originalBytes = try Data(contentsOf: dataFileURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: dataFileURL.path)
        let days = dataSource.load()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: dataFileURL.path)
        try #require(days.isEmpty)

        #expect(dataSource.lastLoadCouldNotRead)
        #expect(!dataSource.save(days))
        #expect(try Data(contentsOf: dataFileURL) == originalBytes)
    }

    @Test func save_afterLoadHitACoordinationError_leavesTheFileUntouched() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let dataFileURL = directory.appendingPathComponent("HealthTrackerData.json")
        try dataSource.save([#require(TestDataBuilder.makeRecordedOptimalDay())])
        let originalBytes = try Data(contentsOf: dataFileURL)
        let presenter = blockCoordination(of: directory)
        let days = dataSource.load()
        NSFileCoordinator.removeFilePresenter(presenter)
        try #require(days.isEmpty)

        #expect(dataSource.lastLoadCouldNotRead)
        dataSource.save(days)

        #expect(try Data(contentsOf: dataFileURL) == originalBytes)
    }

    @Test func save_afterALaterLoadReadsTheFile_writesIt() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let dataFileURL = directory.appendingPathComponent("HealthTrackerData.json")
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        dataSource.save([day])
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: dataFileURL.path)
        let unreadDays = dataSource.load()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: dataFileURL.path)
        try #require(unreadDays.isEmpty)
        let laterDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
        _ = dataSource.load()
        #expect(!dataSource.lastLoadCouldNotRead)

        dataSource.save([day, laterDay])

        #expect(dataSource.load() == [day, laterDay])
    }

    /// A day logged now has a fractional-second date and a water total like 1.8 L that has no exact
    /// binary form; the file the save writes must count as lossless, or every later save keeps a copy.
    @Test func save_overFileItWroteWithFractionalValues_keepsNoCopy() throws {
        let directory = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let dataSource = ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory)
        let day = try #require(RecordedDayData(TestDataBuilder.makeDayData(
            date: TestDataBuilder.fixedDate.addingTimeInterval(0.123_456_789), water: 1.8
        )))
        dataSource.save([day])
        try #require(dataSource.load() == [day])

        dataSource.save([day])

        #expect(try unreadableCopies(in: directory).isEmpty)
    }
}

/// File manager whose `createFile` always fails, so no unreadable copy can be written.
private final nonisolated class FailingCreateFileFileManager: FileManager {
    override func createFile(
        atPath _: String, contents _: Data?, attributes _: [FileAttributeKey: Any]? = nil
    ) -> Bool {
        false
    }
}
