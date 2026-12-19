//
//  DayDataTests+Status.swift
//  HealthTrackerTests
//
//  DayData.status: each tier, its precedence and its threshold boundaries.
//

import Foundation
@testable import HealthTracker
import Testing

extension DayDataTests {
    // MARK: - Status Computation Tests

    @Test func status_isNoData_whenEmpty() {
        let dayData = TestDataBuilder.makeEmptyDay()
        #expect(dayData.status == .noData)
    }

    @Test func status_isIncomplete_whenOnlyOneCategoryFilled() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.water = 1.5
        #expect(dayData.status == .incomplete)
    }

    @Test func status_isIncomplete_whenOnlyMealsFilled() {
        let dayData = TestDataBuilder.makeIncompleteDay()
        #expect(dayData.status == .incomplete)
    }

    @Test func status_isOptimal_whenMeetsAllOptimalCriteria() {
        let dayData = TestDataBuilder.makeOptimalDay()
        #expect(dayData.status == .optimal)
    }

    @Test("Optimal status allows only small meals")
    func status_isOptimal_withOnlySmallMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Snack", quantity: .verySmall, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .optimal)
    }

    @Test("Optimal status allows at most one medium meal")
    func status_isOptimal_withOneMediumMealAndSmallMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 1.8
        dayData.mood = .good

        #expect(dayData.status == .optimal)
    }

    @Test("Two medium meals prevent optimal status")
    func status_isNotOptimal_withTwoMediumMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .medium, satisfaction: .eighty))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status != .optimal)
    }

    @Test("Two medium meals trigger moderate status")
    func status_isModerate_withTwoMediumMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .moderate)
    }

    @Test("Three or more medium meals trigger poor status")
    func status_isPoor_withThreeOrMoreMediumMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Dinner", quantity: .medium, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .poor)
    }

    @Test("Poor status takes priority over moderate when both signals are present")
    func status_isPoor_prioritizedOverModerate() {
        // 2 medium meals (moderate meal signal) + low water (poor signal)
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 0.5
        dayData.mood = .good

        #expect(dayData.status == .poor)
    }

    @Test("Water below 1.8L prevents optimal status")
    func status_isNotOptimal_whenWaterBelowThreshold() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 1.7
        dayData.mood = .good

        #expect(dayData.status != .optimal)
    }

    @Test("Optimal status requires good mood")
    func status_isNotOptimal_whenMoodNotGood() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .neutral

        #expect(dayData.status != .optimal)
    }

    @Test func status_isModerate_withModerateMeals() {
        let dayData = TestDataBuilder.makeModerateDay()
        #expect(dayData.status == .moderate)
    }

    @Test func status_isModerate_withModerateWater() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 1.5
        dayData.mood = .good

        #expect(dayData.status == .moderate)
    }

    @Test func status_isModerate_withNeutralMood() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .neutral

        #expect(dayData.status == .moderate)
    }

    @Test func status_isPoor_whenNoModerateCriteriaMet() {
        let dayData = TestDataBuilder.makePoorDay()
        #expect(dayData.status == .poor)
    }

    @Test func status_isPoor_withLargeMealsAndLowWater() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .large, satisfaction: .hundred))
        dayData.addWorkout(Workout(description: "Walk", duration: Workout.Duration(minutes: 30)))
        dayData.water = 0.5
        dayData.mood = .sad

        #expect(dayData.status == .poor)
    }

    // MARK: - Status Threshold Boundaries

    @Test(
        "Water decides the status at its 1.0 L and 1.8 L thresholds",
        arguments: [(0.99, DayStatus.poor), (1.0, .moderate), (1.79, .moderate), (1.8, .optimal)]
    )
    func status_matchesTier_atWaterThresholds(water: Double, expected: DayStatus) {
        #expect(makeDay(water: water).status == expected)
    }

    @Test(
        "Workout minutes decide the status at the 30-minute threshold",
        arguments: [(29, DayStatus.moderate), (30, .optimal)]
    )
    func status_matchesTier_atWorkoutThreshold(minutes: Int, expected: DayStatus) {
        #expect(makeDay(workoutMinutes: minutes).status == expected)
    }
}
