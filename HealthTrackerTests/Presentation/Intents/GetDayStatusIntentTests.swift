//
//  GetDayStatusIntentTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct GetDayStatusIntentTests {
    private func run(storing day: DayData?) -> (text: String, mockRepository: MockHealthDataRepository) {
        let mockRepository = MockHealthDataRepository()
        if let day {
            mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = RecordedDayData(day)
        }
        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: MockLogger())
        return (GetDayStatusIntent().run(with: useCase, on: TestDataBuilder.fixedDate), mockRepository)
    }

    @Test func run_optimalDay_returnsStatusExplanation() {
        let day = TestDataBuilder.makeOptimalDay()
        #expect(run(storing: day).text == expectLocalized("day_status_explanation.optimal"))
    }

    @Test func run_moderateDay_returnsStatusExplanation() throws {
        let day = TestDataBuilder.makeModerateDay()
        let expected = try #require(day.statusExplanation)
        #expect(run(storing: day).text == expected)
    }

    @Test func run_poorDay_returnsStatusExplanation() throws {
        let day = TestDataBuilder.makePoorDay()
        let expected = try #require(day.statusExplanation)
        #expect(run(storing: day).text == expected)
    }

    @Test func run_incompleteDay_returnsIncompleteLine() {
        let day = TestDataBuilder.makeIncompleteDay()
        #expect(run(storing: day).text == expectLocalized("intent_day_status_incomplete"))
    }

    @Test func run_noStoredDay_returnsNoDataLine() {
        let (text, mockRepository) = run(storing: nil)
        #expect(text == expectLocalized("intent_day_status_no_data"))
        #expect(mockRepository.dayDataForDateCalledWith == TestDataBuilder.fixedDate)
    }

    @Test func dialog_readsVerbatimInAnyHost() {
        // A key as the text: a dialog built as a key would come back translated in the other host
        let text = "intent_day_status_no_data"
        #expect(LocalizedStringResource(String.LocalizationValue(text)).readByForeignHost != text)

        #expect(GetDayStatusIntent.dialog(for: text).readByForeignHost == text)
    }
}
