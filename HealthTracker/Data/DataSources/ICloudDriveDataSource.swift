//
//  ICloudDriveDataSource.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 02/07/26.
//

import CryptoKit
import Foundation

/// Protocol for local data storage operations.
/// Allows for easy testing and future replacement of storage mechanism.
/// Works with `RecordedDayData` to ensure only non-empty days are persisted.
protocol LocalDataSourceProtocol {
    func load() -> [RecordedDayData]
    /// - Returns: Whether it wrote the days; `false` when it skipped or failed the write.
    @discardableResult
    func save(_ days: [RecordedDayData]) -> Bool
    /// Whether the last `load` couldn't read the stored data, so its empty result says nothing
    /// about what is stored.
    var lastLoadCouldNotRead: Bool { get }
}

/// iCloud Drive implementation of local data storage.
/// Persists health data as a user-visible JSON file in the iCloud Documents container.
/// Falls back to local Documents directory when iCloud is unavailable.
///
/// Implicitly `@MainActor` (project default). Synchronous file I/O is acceptable
/// because it targets the local ubiquity container copy (small payload).
final class ICloudDriveDataSource: LocalDataSourceProtocol {
    private let fileName = "HealthTrackerData.json"
    private let backupFileName = "HealthTrackerData.backup.json"
    private let fileCoordinator = NSFileCoordinator()
    private let logger: LoggerProtocol
    private let directoryOverride: URL?
    private let fileManager: FileManager
    /// Where the file lives while iCloud is unavailable.
    private let localDirectory: URL
    /// Set when the last load could not read the data file (a read error, or a coordination
    /// error before the read), so it returned no days and a save could replace the whole history.
    private(set) var lastLoadCouldNotRead = false

    init(
        logger: LoggerProtocol = LoggerFactory.dataLogger(category: "Storage.iCloud"),
        directoryOverride: URL? = nil,
        fileManager: FileManager = .default,
        localDirectory: URL = .documentsDirectory
    ) {
        self.logger = logger
        self.directoryOverride = directoryOverride
        self.fileManager = fileManager
        self.localDirectory = localDirectory
    }

    /// Resolves the file URL: iCloud Documents if available, local Documents otherwise.
    /// Asks the injected `fileManager` for the first ubiquity container (`url(forUbiquityContainerIdentifier: nil)`).
    /// Never force-unwraps — returns local fallback URL if iCloud is unavailable.
    private var fileURL: URL {
        if let directoryOverride {
            return directoryOverride.appendingPathComponent(fileName)
        }

        if let containerURL = fileManager.url(forUbiquityContainerIdentifier: nil) {
            let documentsURL = containerURL.appendingPathComponent("Documents")
            return documentsURL.appendingPathComponent(fileName)
        }

        return localFileURL
    }

    /// The file in the local Documents directory, used while iCloud is unavailable.
    private var localFileURL: URL {
        localDirectory.appendingPathComponent(fileName)
    }

    /// Loads all stored day data from the JSON file.
    /// - Returns: Array of `RecordedDayData`, or empty array if file doesn't exist or decoding fails.
    ///   A day that fails to decode is skipped; `save` keeps a copy of the file before replacing it.
    ///   Empty entries are filtered out during the parse from `DayData` to `RecordedDayData`.
    func load() -> [RecordedDayData] {
        logger.debug("Loading data from iCloud Drive")
        let url = fileURL
        var coordinatorError: NSError?
        var result: [RecordedDayData] = []
        lastLoadCouldNotRead = false

        fileCoordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { coordinatedURL in
            guard fileManager.fileExists(atPath: coordinatedURL.path) else {
                return
            }

            let data: Data
            do {
                data = try Data(contentsOf: coordinatedURL)
            } catch {
                lastLoadCouldNotRead = true
                logger.error("Failed to load from iCloud, could not read the file: \(error.localizedDescription)")
                return
            }

            do {
                let (days, skippedDayCount) = try DayDataContainer.decodeSkippingBadDays(from: data)
                result = days.compactMap(RecordedDayData.init)
                if skippedDayCount > 0 {
                    logger.error("Loaded \(result.count) days and skipped \(skippedDayCount) undecodable days")
                } else {
                    logger.info("Successfully loaded \(result.count) days from iCloud")
                }
            } catch {
                logger.error("Failed to load from iCloud: \(error.localizedDescription)")
            }
        }

        if let coordinatorError {
            lastLoadCouldNotRead = true
            logger.error("File coordination error on read: \(coordinatorError.localizedDescription)")
        }

        // The iCloud file is in use: bring in the days saved while it wasn't
        guard !lastLoadCouldNotRead, directoryOverride == nil, url != localFileURL else {
            return result
        }
        return bringingInLocalDays(to: result, in: url)
    }

    /// Merges the days saved to the local file while iCloud was unavailable into the iCloud file at
    /// `iCloudURL`, as `DataMigration.merging` does: on a date clash iCloud's day wins. Once the save
    /// writes and while iCloud is still available, moves the local file aside to
    /// `HealthTrackerData.local-<hash>.json`, which no load reads, so what the merge dropped survives and
    /// nothing merges twice; until then each load tries again.
    /// - Returns: `cloudDays` with the local days merged in.
    private func bringingInLocalDays(to cloudDays: [RecordedDayData], in iCloudURL: URL) -> [RecordedDayData] {
        let localURL = localFileURL
        guard fileManager.fileExists(atPath: localURL.path) else {
            return cloudDays
        }
        let data: Data
        do {
            data = try Data(contentsOf: localURL)
        } catch {
            logger.error("Kept the local data file: could not read it: \(error.localizedDescription)")
            return cloudDays
        }
        let localDays = (try? DayDataContainer.decodeSkippingBadDays(from: data))?.days
            .compactMap(RecordedDayData.init) ?? []

        let (days, addedCount) = DataMigration.merging(localDays, into: cloudDays)
        guard addedCount == 0 || save(days, to: iCloudURL) else {
            // The merged days, so a save made before the retry keeps the local ones wherever it writes
            logger.error("Kept the local data file: the iCloud save didn't write; will retry on the next load")
            return days
        }
        // iCloud turned off since the load: the local file is the data file again
        guard fileURL == iCloudURL else {
            return days
        }
        let asideURL = localDirectory.appendingPathComponent(Self.copyName("local", of: data))
        do {
            // Same bytes already set aside by an earlier load: this copy adds nothing
            if fileManager.fileExists(atPath: asideURL.path) {
                try fileManager.removeItem(at: localURL)
            } else {
                try fileManager.moveItem(at: localURL, to: asideURL)
            }
            logger.info("Moved \(addedCount) day(s) from the local data file to iCloud")
        } catch {
            logger.error("Kept the local data file: \(error.localizedDescription)")
        }
        return days
    }

    /// `HealthTrackerData.<kind>-<hash>.json`, named from `data`'s bytes so copies of different files
    /// never overwrite each other.
    private static func copyName(_ kind: String, of data: Data) -> String {
        let hash = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        return "HealthTrackerData.\(kind)-\(hash).json"
    }

    /// Before the data file at `url` is replaced, copies it to `HealthTrackerData.unreadable-<hash>.json`
    /// when a save would lose some of it (`DayDataContainer.decodesLosslessly`), so the data this version
    /// can't read or represent survives. The name comes from
    /// the bytes, so copies of different files never overwrite each other. Throws when the copy fails.
    private func keepCopyIfNotFullyReadable(at url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else {
            return
        }
        let data = try Data(contentsOf: url)
        if DayDataContainer.decodesLosslessly(data) {
            return
        }

        let copyURL = url.deletingLastPathComponent().appendingPathComponent(Self.copyName("unreadable", of: data))
        guard fileManager.createFile(atPath: copyURL.path, contents: data) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: copyURL.path])
        }
        logger.info("Kept a copy of the data file it could not fully read in \(copyURL.lastPathComponent)")
    }

    /// Saves day data to the JSON file with pretty-printed formatting.
    /// - Parameter days: Array of `RecordedDayData` to persist.
    /// Creates intermediate directories if needed. Logs errors in DEBUG.
    /// Writes nothing when the last load could not read the file, or when a file that doesn't
    /// fully decode can't be copied first.
    /// - Returns: Whether it wrote the file.
    @discardableResult
    func save(_ days: [RecordedDayData]) -> Bool {
        save(days, to: fileURL)
    }

    /// `save(_:)` to the data file at `url`.
    private func save(_ days: [RecordedDayData], to url: URL) -> Bool {
        logger.debug("Saving \(days.count) days to iCloud Drive")
        guard !lastLoadCouldNotRead else {
            logger.error("Skipped save: the last load could not read the data file")
            return false
        }
        var coordinatorError: NSError?
        var wrote = false

        // The read access makes iCloud download an evicted file, so it can be checked before it's replaced
        fileCoordinator.coordinate(
            readingItemAt: url, options: [],
            writingItemAt: url, options: .forReplacing,
            error: &coordinatorError
        ) { readURL, coordinatedURL in
            do {
                // Ensure the Documents directory exists
                let directory = coordinatedURL.deletingLastPathComponent()
                if !fileManager.fileExists(atPath: directory.path) {
                    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                }
                try keepCopyIfNotFullyReadable(at: readURL)

                let container = DayDataContainer(days: days.map(\.dayData))
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(container)
                try data.write(to: coordinatedURL, options: .atomic)
                wrote = true
                logger.info("Successfully saved \(days.count) days to iCloud")
            } catch {
                logger.error("Failed to save to iCloud: \(error.localizedDescription)")
            }
        }

        if let coordinatorError {
            logger.error("File coordination error on write: \(coordinatorError.localizedDescription)")
        }
        return wrote
    }

    /// Copies the current data file to a rolling backup (`HealthTrackerData.backup.json`)
    /// in the same directory, overwriting any previous backup. Raw byte copy — never
    /// decodes/re-encodes, so it preserves data even when decoding is broken.
    /// The backup is user-visible in the Files app alongside the data file.
    /// - Returns: `true` when it is safe to proceed (backup written, or no data file
    ///   to back up); `false` when the data file exists but the copy failed.
    @discardableResult
    func backUpDataFile() -> Bool {
        logger.debug("Backing up data file")
        let sourceURL = fileURL
        let backupURL = sourceURL.deletingLastPathComponent().appendingPathComponent(backupFileName)
        var coordinatorError: NSError?
        var result = true

        fileCoordinator.coordinate(
            readingItemAt: sourceURL, options: [],
            writingItemAt: backupURL, options: .forReplacing,
            error: &coordinatorError
        ) { readURL, writeURL in
            guard fileManager.fileExists(atPath: readURL.path) else {
                return
            }

            do {
                if fileManager.fileExists(atPath: writeURL.path) {
                    try fileManager.removeItem(at: writeURL)
                }
                try fileManager.copyItem(at: readURL, to: writeURL)
                logger.info("Backed up data file to \(backupURL.lastPathComponent)")
            } catch {
                logger.error("Failed to back up data file: \(error.localizedDescription)")
                result = false
            }
        }

        if let coordinatorError {
            logger.error("File coordination error on backup: \(coordinatorError.localizedDescription)")
            result = false
        }

        return result
    }
}
