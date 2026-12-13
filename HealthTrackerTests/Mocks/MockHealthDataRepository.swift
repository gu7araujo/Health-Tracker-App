//
//  MockHealthDataRepository.swift
//  HealthTrackerTests
//
//  Created for testing purposes.
//

import Foundation
@testable import HealthTracker

/// Mock implementation of `HealthDataRepositoryProtocol` for testing.
/// Allows tests to control return values and verify method calls.
final class MockHealthDataRepository: HealthDataRepositoryProtocol {
    // MARK: - Stored Results

    var loadAllDaysResult: [RecordedDayData] = []
    var dayDataForDateResult: [Date: RecordedDayData] = [:]
    /// What `save(days:)` returns: `false` stands for a write that was skipped or failed.
    var saveResult = true

    // MARK: - Call Tracking

    var saveCalledWithDays: [RecordedDayData]?
    var saveDayDataCalledWith: RecordedDayData?
    var dayDataForDateCalledWith: Date?
    var loadAllDaysCalled = false

    /// The first day of the last `save(days:)`, for tests that store a single day.
    var savedDay: RecordedDayData? {
        saveCalledWithDays?.first
    }

    // MARK: - Protocol Implementation

    /// Returns `loadAllDaysResult` followed by the `dayDataForDateResult` days, oldest first,
    /// so a day stubbed for `dayData(for:)` is also among all the stored days.
    func loadAllDays() -> [RecordedDayData] {
        loadAllDaysCalled = true
        return loadAllDaysResult + dayDataForDateResult.values.sorted { $0.dayData.date < $1.dayData.date }
    }

    func save(days: [RecordedDayData]) -> Bool {
        saveCalledWithDays = days
        return saveResult
    }

    func dayData(for date: Date) -> RecordedDayData? {
        dayDataForDateCalledWith = date

        // Check if we have an exact match in our result dictionary
        if let result = dayDataForDateResult[date] {
            return result
        }

        // Check if we have a match on the same calendar day (ignoring time)
        let calendar = Calendar.current
        return dayDataForDateResult.first { key, _ in
            calendar.isDate(key, inSameDayAs: date)
        }?.value
    }

    func saveDayData(_ dayData: RecordedDayData) {
        saveDayDataCalledWith = dayData
    }
}
