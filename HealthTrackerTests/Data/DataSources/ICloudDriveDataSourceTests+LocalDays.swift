//
//  ICloudDriveDataSourceTests+LocalDays.swift
//  HealthTrackerTests
//
//  Days saved to the local file while iCloud was unavailable move into the iCloud file on a later load (#278).
//

import Foundation
@testable import HealthTracker
import Testing

extension ICloudDriveDataSourceTests {
    /// A data source whose ubiquity container is `container` (none when `nil`), with `local` as its local Documents.
    private func makeDataSource(container: URL?, local: URL) -> ICloudDriveDataSource {
        ICloudDriveDataSource(
            logger: MockLogger(), fileManager: UbiquityFileManager(containerURL: container), localDirectory: local
        )
    }

    private func dataFile(in directory: URL) -> URL {
        directory.appendingPathComponent("HealthTrackerData.json")
    }

    @Test func load_bringsInDaysSavedWhileICloudWasUnavailable() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        try #require(makeDataSource(container: nil, local: local).save([day]))

        #expect(makeDataSource(container: container, local: local).load() == [day])
    }

    @Test func load_movesLocalDaysIntoICloudFileAndRemovesLocalFile() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
        let localDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
        try #require(makeDataSource(container: container, local: local).save([cloudDay]))
        try #require(makeDataSource(container: nil, local: local).save([localDay]))

        _ = makeDataSource(container: container, local: local).load()

        let iCloudFile = ICloudDriveDataSource(
            logger: MockLogger(), directoryOverride: container.appendingPathComponent("Documents")
        )
        #expect(iCloudFile.load() == [cloudDay, localDay])
        #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
    }

    @Test func load_keepsICloudDayOnDateClash_addingLocalEntriesItLacks() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        // Optimal: two meals, water 2.0, mood good. Poor, same date: three other meals, water 0.5, mood sad.
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
        let localDay = try #require(TestDataBuilder.makeRecordedPoorDay())
        try #require(makeDataSource(container: container, local: local).save([cloudDay]))
        try #require(makeDataSource(container: nil, local: local).save([localDay]))

        let days = makeDataSource(container: container, local: local).load()

        let day = try #require(days.first)
        #expect(days.count == 1)
        #expect(day.dayData.water == 2.0)
        #expect(day.dayData.mood == .good)
        #expect(day.dayData.meals.count == 5)
    }

    @Test func load_keepsLocalFile_whenICloudSaveDoesNotWrite() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: container.path)
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
        try #require(makeDataSource(container: nil, local: local).save([localDay]))
        // A read-only container can't take the iCloud Documents directory, so the save writes nothing
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: container.path)

        let days = makeDataSource(container: container, local: local).load()

        #expect(days == [localDay])
        #expect(makeDataSource(container: nil, local: local).load() == [localDay])
    }

    @Test func load_keepsCopyOfLocalFile_whenItHoldsDataASaveWouldLose() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
        // A key a newer app version wrote, which this version drops
        var json = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(DayDataContainer(days: [localDay.dayData]))
        ) as? [String: Any])
        var days = try #require(json["days"] as? [[String: Any]])
        days[0]["sleepHours"] = 7.5
        json["days"] = days
        try JSONSerialization.data(withJSONObject: json).write(to: dataFile(in: local))

        #expect(makeDataSource(container: container, local: local).load() == [localDay])

        let remaining = try FileManager.default.contentsOfDirectory(atPath: local.path)
        #expect(remaining.count == 1)
        #expect(remaining.first?.hasPrefix("HealthTrackerData.unreadable-") == true)
    }

    @Test func load_keepsLocalFileItCannotDecode() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let invalidJSON = Data("{ this is not valid json !!!".utf8)
        try invalidJSON.write(to: dataFile(in: local))

        #expect(makeDataSource(container: container, local: local).load().isEmpty)
        #expect(try Data(contentsOf: dataFile(in: local)) == invalidJSON)
    }

    @Test func load_leavesLocalFile_whenICloudFileCouldNotBeRead() throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
        let localDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
        try #require(makeDataSource(container: container, local: local).save([cloudDay]))
        try #require(makeDataSource(container: nil, local: local).save([localDay]))
        let presenter = blockCoordination(of: container.appendingPathComponent("Documents"))
        defer { NSFileCoordinator.removeFilePresenter(presenter) }

        #expect(makeDataSource(container: container, local: local).load().isEmpty)
        #expect(FileManager.default.fileExists(atPath: dataFile(in: local).path))
    }
}
