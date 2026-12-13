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
final class MockLocalDataSource: LocalDataSourceProtocol {
    // MARK: - Stored Results

    var loadResult: [RecordedDayData] = []
    /// When true, `save` also replaces `loadResult`, so a later `load` returns what was saved.
    var saveUpdatesLoadResult = false

    // MARK: - Call Tracking

    var saveCalledWith: [RecordedDayData]?
    var loadCalled = false

    // MARK: - Protocol Implementation

    func load() -> [RecordedDayData] {
        loadCalled = true
        return loadResult
    }

    func save(_ days: [RecordedDayData]) {
        saveCalledWith = days
        if saveUpdatesLoadResult {
            loadResult = days
        }
    }
}
