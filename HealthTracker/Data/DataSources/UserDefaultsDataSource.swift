//
//  UserDefaultsDataSource.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import Foundation

/// The legacy store the iCloud migration reads from.
protocol LegacyDataSource {
    /// The days it holds, and how many it skipped because they failed to decode.
    func loadSkippingBadDays() -> (days: [RecordedDayData], skippedDayCount: Int)
}

/// The pre-iCloud store: day data in `UserDefaults`, read once by the iCloud migration.
/// Read-only: the app no longer writes it, and the migration clears it through `MigrationFlagStore`.
final class UserDefaultsDataSource: LegacyDataSource {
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

    /// Loads all stored day data from UserDefaults.
    /// - Returns: The days, or none if the store is empty or the data isn't a container. A day that fails
    ///   to decode is skipped and counted. Empty entries are filtered out during the parse to `RecordedDayData`.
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
}
