//
//  UserDefaultsDataSource.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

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

/// The legacy store the iCloud migration reads from.
protocol LegacyDataSource {
    /// The days it holds, and how many it skipped because they failed to decode.
    func loadSkippingBadDays() -> (days: [RecordedDayData], skippedDayCount: Int)
}

/// UserDefaults-based implementation of local data storage.
/// Extracts persistence logic from the presentation layer.
final class UserDefaultsDataSource: LocalDataSourceProtocol, LegacyDataSource {
    private let userDefaults: UserDefaults
    private let storageKey: String
    private let logger: LoggerProtocol

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "store",
        logger: LoggerProtocol = LoggerFactory.dataLogger(category: "Storage.UserDefaults")
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
        self.logger = logger
    }

    /// Always `false`: reading UserDefaults can't fail the way reading a file can.
    let lastLoadCouldNotRead = false

    /// Loads all stored day data from UserDefaults.
    /// - Returns: Array of `RecordedDayData`, or empty array if none exist or the data isn't a container.
    ///   A day that fails to decode is skipped.
    ///   Empty entries are filtered out during the parse from `DayData` to `RecordedDayData`.
    func load() -> [RecordedDayData] {
        loadSkippingBadDays().days
    }

    func loadSkippingBadDays() -> (days: [RecordedDayData], skippedDayCount: Int) {
        logger.debug("Loading data from UserDefaults")
        guard let data = userDefaults.data(forKey: storageKey) else {
            return ([], 0)
        }

        do {
            let (days, skippedDayCount) = try DayDataContainer.decodeSkippingBadDays(from: data)
            let decoded = days.compactMap(RecordedDayData.init)
            if skippedDayCount > 0 {
                logger.error("Loaded \(decoded.count) days and skipped \(skippedDayCount) undecodable days")
            } else {
                logger.info("Successfully loaded \(decoded.count) days from UserDefaults")
            }
            return (decoded, skippedDayCount)
        } catch {
            logger.error("Failed to decode UserDefaults data: \(error.localizedDescription)")
            return ([], 0)
        }
    }

    /// Saves day data to UserDefaults.
    /// - Parameter days: Array of `RecordedDayData` to persist.
    /// - Returns: Whether it wrote the days.
    @discardableResult
    func save(_ days: [RecordedDayData]) -> Bool {
        logger.debug("Saving \(days.count) days to UserDefaults")
        let container = DayDataContainer(days: days.map(\.dayData))

        do {
            let data = try JSONEncoder().encode(container)
            userDefaults.set(data, forKey: storageKey)
            logger.info("Successfully saved \(days.count) days to UserDefaults")
            return true
        } catch {
            logger.error("Failed to save to UserDefaults: \(error.localizedDescription)")
            return false
        }
    }
}
