//
//  ICloudDriveDataSourceTests+LocalDays.swift
//  HealthTrackerTests
//
//  Days saved to the local file while iCloud was unavailable move into the iCloud file on a later load (#278).
//

import Foundation
@testable import HealthTracker
import Synchronization
import Testing

/// File manager that reports `containerURL` as the iCloud ubiquity container on the first ask only, as if
/// iCloud turned off right after.
private final nonisolated class ICloudOnceFileManager: FileManager {
    let containerURL: URL
    private let asked = Mutex(false)

    init(containerURL: URL) {
        self.containerURL = containerURL
        super.init()
    }

    override func url(forUbiquityContainerIdentifier _: String?) -> URL? {
        asked.withLock { wasAsked in
            defer { wasAsked = true }
            return wasAsked ? nil : containerURL
        }
    }
}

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

    /// The bytes of every `HealthTrackerData.local-*.json` file in `directory`: local files set aside.
    private func setAsideFiles(in directory: URL) throws -> Set<Data> {
        try Set(
            FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("HealthTrackerData.local-") }
                .map { try Data(contentsOf: $0) }
        )
    }

    @Test func load_bringsInDaysSavedWhileICloudWasUnavailable() throws {
        try withContainerAndLocal { container, local in
            let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([day]))

            #expect(makeDataSource(container: container, local: local).load() == [day])
        }
    }

    @Test func load_movesLocalDaysIntoICloudFileAndSetsLocalFileAside() throws {
        try withContainerAndLocal { container, local in
            let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            let localDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDatePlusOne))
            try #require(makeDataSource(container: container, local: local).save([cloudDay]))
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            let localBytes = try Data(contentsOf: dataFile(in: local))

            _ = makeDataSource(container: container, local: local).load()

            #expect(daysInFile(in: container.appendingPathComponent("Documents")) == [cloudDay, localDay])
            #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
            #expect(try setAsideFiles(in: local) == [localBytes])
        }
    }

    @Test func load_keepsICloudDayOnDateClash_addingLocalEntriesItLacks() throws {
        try withContainerAndLocal { container, local in
            // Optimal: two meals, water 2.0, mood good. Poor, same date: three other meals, water 0.5, mood sad.
            let cloudDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            let localDay = try #require(TestDataBuilder.makeRecordedPoorDay())
            try #require(makeDataSource(container: container, local: local).save([cloudDay]))
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            let localBytes = try Data(contentsOf: dataFile(in: local))

            let days = makeDataSource(container: container, local: local).load()

            let day = try #require(days.first)
            #expect(days.count == 1)
            #expect(day.dayData.water == 2.0)
            #expect(day.dayData.mood == .good)
            #expect(day.dayData.meals.count == 5)
            // The local water and mood the clash dropped survive in the file set aside
            #expect(try setAsideFiles(in: local) == [localBytes])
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

    @Test func load_savesToTheICloudFileItReadAndKeepsLocalFile_whenICloudTurnsOffDuringTheLoad() throws {
        try withContainerAndLocal { container, local in
            let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            let dataSource = ICloudDriveDataSource(
                logger: MockLogger(), fileManager: ICloudOnceFileManager(containerURL: container), localDirectory: local
            )

            _ = dataSource.load()

            #expect(daysInFile(in: container.appendingPathComponent("Documents")) == [localDay])
            // With iCloud off, the local file is the data file again
            #expect(daysInFile(in: local) == [localDay])
        }
    }

    @Test func load_returnsMergedDaysAndKeepsLocalFile_whenICloudSaveDoesNotWrite() throws {
        try withContainerAndLocal { container, local in
            let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            // A read-only container can't take the iCloud Documents directory, so the save writes nothing
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: container.path)

            #expect(makeDataSource(container: container, local: local).load() == [localDay])
            #expect(daysInFile(in: local) == [localDay])
        }
    }

    @Test(arguments: LossyDataFile.allCases)
    func load_setsAsideLocalFileItCannotFullyRead(file: LossyDataFile) throws {
        try withContainerAndLocal { container, local in
            let bytes = try write(file, keeping: TestDataBuilder.makeOptimalDay(), in: local)
            let localDays = daysInFile(in: local)

            #expect(makeDataSource(container: container, local: local).load() == localDays)
            #expect(try setAsideFiles(in: local) == [bytes])
            #expect(!FileManager.default.fileExists(atPath: dataFile(in: local).path))
        }
    }

    @Test func load_keepsLocalFile_whenItCannotBeSetAside() throws {
        try withContainerAndLocal { container, local in
            let localDay = try #require(TestDataBuilder.makeRecordedOptimalDay())
            try #require(makeDataSource(container: nil, local: local).save([localDay]))
            // A read-only local directory can't take the renamed file
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: local.path)

            #expect(makeDataSource(container: container, local: local).load() == [localDay])
            #expect(daysInFile(in: local) == [localDay])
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
