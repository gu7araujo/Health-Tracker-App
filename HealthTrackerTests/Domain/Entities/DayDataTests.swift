//
//  DayDataTests.swift
//  HealthTrackerTests
//
//  Tests for the DayData entity: initialization, water, category counting and conformances.
//  Status, status explanation and editing tests live in the DayDataTests+*.swift extensions.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct DayDataTests {
    // MARK: - Fixtures

    func makeSmallMeal(_ description: String) -> Meal {
        Meal(description: description, quantity: .small, satisfaction: .fifty)
    }

    /// One small meal plus the given water, workout minutes and mood: optimal at 2.0 L, 30 min and a good mood.
    func makeDay(water: Double = 2.0, workoutMinutes: Int = 30, mood: Mood = .good) -> DayData {
        TestDataBuilder.makeDayData(
            meals: [makeSmallMeal("A")],
            workouts: [Workout(description: "Run", duration: Workout.Duration(minutes: workoutMinutes))],
            water: water,
            mood: mood
        )
    }

    // MARK: - Initialization Tests

    @Test func initialization_createsEmptyDayData() {
        let date = TestDataBuilder.fixedDate
        let dayData = DayData(date: date)

        #expect(dayData.date == date)
        #expect(dayData.meals.isEmpty)
        #expect(dayData.workouts.isEmpty)
        #expect(dayData.water == nil)
        #expect(dayData.mood == nil)
    }

    @Test func initialization_withAllParameters() {
        let date = TestDataBuilder.fixedDate
        let meals = [Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)]
        let workouts = [Workout(description: "Run", duration: Workout.Duration(minutes: 30))]

        let dayData = DayData(
            date: date,
            meals: meals,
            workouts: workouts,
            water: 1.5,
            mood: .good
        )

        #expect(dayData.date == date)
        #expect(dayData.meals.count == 1)
        #expect(dayData.workouts.count == 1)
        #expect(dayData.water == 1.5)
        #expect(dayData.mood == .good)
    }

    // MARK: - Water Operations

    @Test func addWater_toNil_startsFromZero() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addWater(liters: 0.25)
        #expect(dayData.water == 0.25)
    }

    @Test func addWater_addsToExistingTotal() {
        var dayData = DayData(date: TestDataBuilder.fixedDate, water: 1.5)
        dayData.addWater(liters: 0.25)
        #expect(dayData.water == 1.75)
    }

    @Test func addWater_clampsAtFiveLiters() {
        var dayData = DayData(date: TestDataBuilder.fixedDate, water: 4.9)
        dayData.addWater(liters: 0.25)
        #expect(dayData.water == 5.0)
    }

    @Test func addWater_roundsToTwoDecimals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate, water: 0.1)
        dayData.addWater(liters: 0.2) // 0.30000000000000004 in raw Double math
        #expect(dayData.water == 0.3)
        dayData.addWater(liters: 0.333)
        #expect(dayData.water == 0.63)
    }

    /// Slider values are multiples of 0.1 in `Double`, which can land just off the decimal the card shows.
    @Test(arguments: [
        (1.7999999999999998, 1.8),
        (0.9999999999999999, 1.0),
        (1.7000000000000002, 1.7)
    ])
    func setWater_roundsToTwoDecimals(liters: Double, stored: Double) {
        var dayData = DayData(date: TestDataBuilder.fixedDate, water: 3.0)
        dayData.setWater(liters: liters)
        #expect(dayData.water == stored)
    }

    @Test func setWater_clampsAtFiveLiters() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.setWater(liters: 5.5)
        #expect(dayData.water == 5.0)
    }

    @Test(arguments: [0.0, -1.0])
    func setWater_zeroOrNegative_leavesWaterUnrecorded(liters: Double) {
        var dayData = DayData(date: TestDataBuilder.fixedDate, water: 1.5)
        dayData.setWater(liters: liters)
        #expect(dayData.water == nil)
    }

    @Test func addWater_zeroTotal_leavesWaterUnrecorded() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addWater(liters: 0)
        #expect(dayData.water == nil)
    }

    // MARK: - Helper Methods Tests

    @Test func filledCategoriesCount_isZero_whenEmpty() {
        let dayData = TestDataBuilder.makeEmptyDay()
        #expect(dayData.status == .noData) // Verifies filledCategoriesCount is 0
    }

    @Test func filledCategoriesCount_isOne_withOnlyMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        #expect(dayData.status == .incomplete)
    }

    @Test func filledCategoriesCount_isTwo_withMealsAndWater() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.water = 1.0
        // With 2 categories the day is rated: 1.0 L and no workout make it moderate
        #expect(dayData.status == .moderate)
    }

    @Test func filledCategoriesCount_isTwo_withWorkoutsAndWater() {
        let dayData = TestDataBuilder.makeDayData(
            workouts: [Workout(description: "Walk", duration: Workout.Duration(minutes: 20))],
            water: 2.0
        )
        // Rated, not incomplete: a 20-minute workout makes it moderate
        #expect(dayData.status == .moderate)
    }

    @Test func filledCategoriesCount_isTwo_withMoodAndWater() {
        let dayData = TestDataBuilder.makeDayData(water: 2.0, mood: .neutral)
        // Rated, not incomplete: no workout time makes it moderate
        #expect(dayData.status == .moderate)
    }

    @Test func filledCategoriesCount_isThree_withMealsWaterAndWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 1.5
        #expect(dayData.status == .moderate)
    }

    @Test func filledCategoriesCount_isFour_withAllCategories() {
        let dayData = TestDataBuilder.makeOptimalDay()
        #expect(dayData.status == .optimal)
    }

    // MARK: - Codable Tests

    @Test func codable_roundTrip_preservesAllData() throws {
        let original = TestDataBuilder.makeOptimalDay()

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayData.self, from: encoded)

        #expect(decoded == original)
        #expect(decoded.meals.count == original.meals.count)
        #expect(decoded.workouts.count == original.workouts.count)
        #expect(decoded.water == original.water)
        #expect(decoded.mood == original.mood)
    }

    @Test func codable_roundTrip_withEmptyDay() throws {
        let original = TestDataBuilder.makeEmptyDay()

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayData.self, from: encoded)

        #expect(decoded == original)
    }

    // MARK: - Equatable Tests

    @Test func equatable_sameValues_areEqual() {
        let dayData1 = TestDataBuilder.makeOptimalDay()
        let dayData2 = dayData1 // Same instance should be equal to itself

        #expect(dayData1 == dayData2)
    }

    @Test func equatable_differentDates_areNotEqual() {
        let dayData1 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDate)
        let dayData2 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDatePlusOne)

        #expect(dayData1 != dayData2)
    }

    @Test func equatable_differentMeals_areNotEqual() {
        var dayData1 = DayData(date: TestDataBuilder.fixedDate)
        dayData1.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))

        var dayData2 = DayData(date: TestDataBuilder.fixedDate)
        dayData2.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty))

        #expect(dayData1 != dayData2)
    }

    // MARK: - Identifiable Tests

    @Test func identifiable_idEqualsDate() {
        let date = TestDataBuilder.fixedDate
        let dayData = DayData(date: date)

        #expect(dayData.id == date)
    }

    @Test(arguments: [HealthSection.meal, .workout])
    func healthSection_idIsTheSectionItself(section: HealthSection) {
        #expect(section.id == section)
    }
}
