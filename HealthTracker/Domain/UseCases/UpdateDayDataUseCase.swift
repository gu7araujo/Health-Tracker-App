//
//  UpdateDayDataUseCase.swift
//  HealthTracker
//

import Foundation

/// A day's data before and after a change, so callers can report or undo it.
typealias DayDataChange = (before: DayData, after: DayData)

/// Use case for changing one day's data against the latest stored copy (load → mutate → persist).
/// Used by App Intents and their undo actions, which run outside `MainViewModel`'s in-memory state.
final class UpdateDayDataUseCase {
    private let repository: HealthDataRepositoryProtocol
    private let logger: LoggerProtocol

    init(repository: HealthDataRepositoryProtocol, logger: LoggerProtocol) {
        self.repository = repository
        self.logger = logger
    }

    /// Applies a change to one day and persists it.
    /// If the change leaves the day empty, the day is removed instead, so only recorded days are stored.
    /// A change that leaves the day as it was writes nothing.
    /// It loads the stored days once, so the day it changes and the days it saves come from the same read (#260).
    /// - Parameters:
    ///   - date: The day to change.
    ///   - change: The mutation to apply.
    /// - Returns: The day before and after the change.
    @discardableResult
    func execute(for date: Date, _ change: (inout DayData) -> Void) -> DayDataChange {
        var days = repository.loadAllDays()
        let index = days.firstIndex { Calendar.current.isDate($0.dayData.date, inSameDayAs: date) }
        let before = index.map { days[$0].dayData } ?? DayData(date: date)
        var after = before
        change(&after)
        guard after != before else { return (before, after) }

        if let index {
            days.remove(at: index)
        }
        if let recorded = RecordedDayData(after) {
            days.insert(recorded, at: index ?? days.endIndex)
        }
        // A save that doesn't write isn't reported to the intents yet (#270)
        _ = repository.save(days: days)
        logger.info("Updated day data for date: \(date)")
        return (before, after)
    }
}
