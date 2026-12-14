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
    /// What `save` returns: `false` stands for a write that was skipped or failed.
    var saveResult = true

    // MARK: - Call Tracking

    var saveCalledWith: [RecordedDayData]?
    var loadCalled = false

    // MARK: - Protocol Implementation

    func load() -> [RecordedDayData] {
        loadCalled = true
        return loadResult
    }

    func loadSkippingBadDays() -> (days: [RecordedDayData], skippedDayCount: Int) {
        (load(), 0)
    }

    func save(_ days: [RecordedDayData]) -> Bool {
        saveCalledWith = days
        return saveResult
    }
}
