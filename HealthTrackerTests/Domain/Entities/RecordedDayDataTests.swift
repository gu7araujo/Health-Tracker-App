//
//  RecordedDayDataTests.swift
//  HealthTrackerTests
//
//  Tests for RecordedDayData entity covering failable initializer validation.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct RecordedDayDataTests {
    /// The four categories a day can record; any one of them alone makes the day worth storing.
    enum Category: CaseIterable {
        case meals, workouts, water, mood
    }

    private static func day(recording category: Category) -> DayData {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        switch category {
        case .meals: dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        case .workouts: dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        case .water: dayData.water = 1.5
        case .mood: dayData.mood = .good
        }
        return dayData
    }

    // MARK: - Failable Initializer Tests

    @Test func initialization_returnsNil_whenCompletelyEmpty() {
        let dayData = TestDataBuilder.makeEmptyDay()
        let recordedDayData = RecordedDayData(dayData)

        #expect(recordedDayData == nil)
    }

    @Test("A single recorded category is enough to parse the day", arguments: Category.allCases)
    func initialization_succeeds_withOnlyOneCategory(category: Category) throws {
        let dayData = Self.day(recording: category)

        let recordedDayData = try #require(RecordedDayData(dayData))

        #expect(recordedDayData.dayData == dayData)
    }

    @Test func initialization_preservesAllDayDataProperties() throws {
        let original = TestDataBuilder.makeOptimalDay()

        let recorded = try #require(RecordedDayData(original))

        #expect(recorded.dayData == original)
    }

    // MARK: - Identifiable Tests

    @Test func identifiable_idEqualsDate() throws {
        let date = TestDataBuilder.fixedDate
        var dayData = DayData(date: date)
        dayData.water = 1.5

        let recordedDayData = try #require(RecordedDayData(dayData))

        #expect(recordedDayData.id == date)
    }

    // MARK: - Equatable Tests

    // Each side is unwrapped first: two nils compare equal, so an init that returned nil would pass.

    @Test func equatable_sameValues_areEqual() throws {
        let dayData = TestDataBuilder.makeOptimalDay()
        let recorded1 = try #require(RecordedDayData(dayData))
        let recorded2 = try #require(RecordedDayData(dayData))

        #expect(recorded1 == recorded2)
    }

    @Test func equatable_differentDates_areNotEqual() throws {
        let dayData1 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDate)
        let dayData2 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDatePlusOne)

        let recorded1 = try #require(RecordedDayData(dayData1))
        let recorded2 = try #require(RecordedDayData(dayData2))

        #expect(recorded1 != recorded2)
    }

    @Test func equatable_differentMeals_areNotEqual() throws {
        var dayData1 = DayData(date: TestDataBuilder.fixedDate)
        dayData1.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))

        var dayData2 = DayData(date: TestDataBuilder.fixedDate)
        dayData2.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty))

        let recorded1 = try #require(RecordedDayData(dayData1))
        let recorded2 = try #require(RecordedDayData(dayData2))

        #expect(recorded1 != recorded2)
    }
}
