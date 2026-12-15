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
    /// Runs `body` with two temp directories, the ubiquity container and the local Documents, then removes them.
    private func withContainerAndLocal(_ body: (_ container: URL, _ local: URL) throws -> Void) throws {
        let container = try makeTempDirectory()
        let local = try makeTempDirectory()
        defer {
            for directory in [container, local] {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
            }
            try? FileManager.default.removeItem(at: container)
            try? FileManager.default.removeItem(at: local)
        }
        try body(container, local)
    }

    /// A data source whose ubiquity container is `container` (none when `nil`), with `local` as its local Documents.
    private func makeDataSource(container: URL?, local: URL) -> ICloudDriveDataSource {
        ICloudDriveDataSource(
            logger: MockLogger(), fileManager: UbiquityFileManager(containerURL: container), localDirectory: local
        )
    }

    /// Reads the file in `directory` only, without bringing in any other.
    private func daysInFile(in directory: URL) -> [RecordedDayData] {
        ICloudDriveDataSource(logger: MockLogger(), directoryOverride: directory).load()
    }

    private func dataFile(in directory: URL) -> URL {
        directory.appendingPathComponent("HealthTrackerData.json")
    }

    @Test func load_bringsInDaysSavedWhileICloudWasUnavailable() throws {
        try withContainerAndLocal { container, local in
            let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([day]))

            #expect(makeDataSource(container: container, local: local).load() == [day])
        }
    }

    @Test func load_movesLocalDaysIntoICloudFileAndRemovesLocalFile() throws {
        try withContainerAndLocal { container, local in
            let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            let localDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
            try #require(makeDataSource(container: container, local: local).save([cloudDay]))
            try #require(makeDataSource(container: nil, local: local).save([localDay]))

            _ = makeDataSource(container: container, local: local).load()

            #expect(daysInFile(in: container.appendingPathComponent("Documents")) == [cloudDay, localDay])
            #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
        }
    }

    @Test func load_keepsICloudDayOnDateClash_addingLocalEntriesItLacks() throws {
        try withContainerAndLocal { container, local in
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
    }

    @Test func load_keepsLocalFile_whenICloudSaveDoesNotWrite() throws {
        try withContainerAndLocal { container, local in
            let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            // A read-only container can't take the iCloud Documents directory, so the save writes nothing
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: container.path)

            #expect(makeDataSource(container: container, local: local).load().isEmpty)
            #expect(daysInFile(in: local) == [localDay])
        }
    }

    @Test func load_withoutICloud_keepsTheLocalFile() throws {
        try withContainerAndLocal { _, local in
            let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
            let dataSource = makeDataSource(container: nil, local: local)
            try #require(dataSource.save([day]))

            #expect(dataSource.load() == [day])
            #expect(FileManager.default.fileExists(atPath: dataFile(in: local).path))
        }
    }

    @Test(arguments: [LossyDataFile.oneUndecodableDay, .newerVersionKey, .outOfRangeDuration])
    func load_keepsCopyOfLocalFile_whenItHoldsDataASaveWouldLose(file: LossyDataFile) throws {
        try withContainerAndLocal { container, local in
            let bytes = try write(file, keeping: TestDataBuilder.makeOptimalDay(), in: local)
            let localDays = daysInFile(in: local)
            try #require(!localDays.isEmpty)

            #expect(makeDataSource(container: container, local: local).load() == localDays)
            #expect(try unreadableCopies(in: local) == [bytes])
            #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
        }
    }

    @Test func load_keepsLocalFile_whenItsCopyFails() throws {
        try withContainerAndLocal { container, local in
            let bytes = try write(.newerVersionKey, keeping: TestDataBuilder.makeOptimalDay(), in: local)
            // A read-only local directory takes no copy, so the file it would lose data from stays
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: local.path)

            _ = makeDataSource(container: container, local: local).load()

            #expect(try Data(contentsOf: dataFile(in: local)) == bytes)
        }
    }

    @Test func load_movesUndecodableLocalFileAsideToACopy() throws {
        try withContainerAndLocal { container, local in
            let bytes = try write(.invalidJSON, keeping: TestDataBuilder.makeOptimalDay(), in: local)

            #expect(makeDataSource(container: container, local: local).load().isEmpty)
            #expect(try unreadableCopies(in: local) == [bytes])
            #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
        }
    }

    @Test func load_leavesLocalFile_whenICloudFileCouldNotBeRead() throws {
        try withContainerAndLocal { container, local in
            let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            let localDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
            try #require(makeDataSource(container: container, local: local).save([cloudDay]))
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            let presenter = blockCoordination(of: container.appendingPathComponent("Documents"))
            defer { NSFileCoordinator.removeFilePresenter(presenter) }

            #expect(makeDataSource(container: container, local: local).load().isEmpty)
            #expect(daysInFile(in: local) == [localDay])
        }
    }
}
