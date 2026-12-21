//
//  MockLocalDataSource.swift
//  HealthTrackerTests
//
//  Created for testing purposes.
//

import Foundation
@testable import HealthTracker

/// Mock implementation of `LocalDataSourceProtocol` for testing.
/// Allows tests to control return values and verify method calls.
final class MockLocalDataSource: LocalDataSourceProtocol, LegacyDataSource {
    // MARK: - Stored Results

    var loadResult: [RecordedDayData] = []
    /// How many undecodable days `loadSkippingBadDays` reports beside `loadResult`.
    var skippedDayCountResult = 0
    /// What `save` returns: `false` stands for a write that was skipped or failed.
    var saveResult = true
    /// `true` stands for a load that couldn't read the stored data; `load` copies it to `lastLoadCouldNotRead`.
    var loadCouldNotReadResult = false
    private(set) var lastLoadCouldNotRead = false

    // MARK: - Call Tracking

    var saveCalledWith: [RecordedDayData]?
    var loadCalled = false

    // MARK: - Protocol Implementation

    func load() -> [RecordedDayData] {
        loadCalled = true
        lastLoadCouldNotRead = loadCouldNotReadResult
        return loadResult
    }

    func loadSkippingBadDays() -> (days: [RecordedDayData], skippedDayCount: Int) {
        (load(), skippedDayCountResult)
    }

    func save(_ days: [RecordedDayData]) -> Bool {
        saveCalledWith = days
        return saveResult
    }
}
