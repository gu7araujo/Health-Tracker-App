//
//  LogMoodIntentTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct LogMoodIntentTests {
    // Swift Testing builds a fresh suite instance per test, so each test gets its own mock
    private let mockRepository = MockHealthDataRepository()
    private let useCase: UpdateDayDataUseCase

    init() {
        useCase = UpdateDayDataUseCase(repository: mockRepository, logger: MockLogger())
    }

    private func makeIntent(mood: MoodAppEnum) -> LogMoodIntent {
        let intent = LogMoodIntent()
        intent.mood = mood
        return intent
    }

    @Test func run_setsMoodAndKeepsOtherFields() throws {
        let intent = makeIntent(mood: .sad)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(
            DayData(date: TestDataBuilder.fixedDate, water: 1.0, mood: .good)
        )

        intent.run(with: useCase, on: TestDataBuilder.fixedDate)

        let saved = try #require(mockRepository.savedDay)
        #expect(saved.dayData == DayData(date: TestDataBuilder.fixedDate, water: 1.0, mood: .sad))
    }

    @Test func registerUndo_restoresPreviousMood() throws {
        let intent = makeIntent(mood: .sad)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(
            DayData(date: TestDataBuilder.fixedDate, water: 1.0, mood: .good)
        )
        let change = intent.run(with: useCase, on: TestDataBuilder.fixedDate)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = mockRepository.savedDay

        try UndoManager.registerAndUndo(against: mockRepository) {
            intent.registerUndo(on: $0, useCase: $1, change: change)
        }

        let saved = try #require(mockRepository.savedDay)
        #expect(saved.dayData.mood == .good)
    }

    @Test func registerUndo_keepsMoodChangedSince() throws {
        let intent = makeIntent(mood: .sad)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(
            DayData(date: TestDataBuilder.fixedDate, mood: .good)
        )
        let change = intent.run(with: useCase, on: TestDataBuilder.fixedDate)
        // Mood changed in the app after the intent set it
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(
            DayData(date: TestDataBuilder.fixedDate, mood: .neutral)
        )
        mockRepository.saveCalledWithDays = nil

        try UndoManager.registerAndUndo(against: mockRepository) {
            intent.registerUndo(on: $0, useCase: $1, change: change)
        }

        // The later mood stays, so the undo has nothing to write
        #expect(mockRepository.saveCalledWithDays == nil)
    }

    @Test func registerUndo_withSameMood_registersNoUndo() {
        let intent = makeIntent(mood: .good)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(
            DayData(date: TestDataBuilder.fixedDate, mood: .good)
        )
        let change = intent.run(with: useCase, on: TestDataBuilder.fixedDate)
        let undoManager = UndoManager()

        intent.registerUndo(on: undoManager, useCase: useCase, change: change)

        // With groupsByEvent, a registration opens a group that stays open until the run loop turns, so
        // groupingLevel shows whether anything was registered (canUndo can't: an empty closed group counts).
        // Nothing changed, so the system must not offer an Undo that does nothing.
        #expect(undoManager.groupingLevel == 0)
    }

    @Test func registerUndo_withNoPriorMood_dropsTheNowEmptyDay() throws {
        let intent = makeIntent(mood: .neutral)
        let change = intent.run(with: useCase, on: TestDataBuilder.fixedDate)
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = mockRepository.savedDay

        try UndoManager.registerAndUndo(against: mockRepository) {
            intent.registerUndo(on: $0, useCase: $1, change: change)
        }

        #expect(mockRepository.saveCalledWithDays == [])
    }

    @Test func parameterSummary_bindsMood() {
        let summary = LogMoodIntent.parameterSummary

        #expect(summary.sentenceFormat == "intent_log_mood_summary ${parameter0}")
        #expect(summary.sentenceParameters(of: LogMoodIntent.self) == [\LogMoodIntent.$mood])
    }

    @Test func dialog_readsInTheAppsLanguageInAnyHost() {
        let expected = String(format: expectLocalized("intent_log_mood_dialog %@"), Mood.sad.localizedName)

        #expect(LogMoodIntent.dialog(for: .sad).readByForeignHost == expected)
    }

    @Test func moodPrompt_readsInTheAppsLanguageInAnyHost() {
        #expect(LogMoodIntent.moodPrompt.readByForeignHost == expectLocalized("intent_param_mood_prompt"))
    }
}
