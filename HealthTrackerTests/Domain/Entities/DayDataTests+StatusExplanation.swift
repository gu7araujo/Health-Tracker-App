//
//  DayDataTests+StatusExplanation.swift
//  HealthTrackerTests
//
//  DayData.statusExplanation: the header and reasons for each tier.
//

import Foundation
@testable import HealthTracker
import Testing

extension DayDataTests {
    // MARK: - Status Explanation Tests

    @Test func statusExplanation_isNil_forNoData() {
        #expect(TestDataBuilder.makeEmptyDay().statusExplanation == nil)
    }

    @Test func statusExplanation_isNil_forIncomplete() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.water = 1.5
        #expect(dayData.statusExplanation == nil)
    }

    @Test func statusExplanation_optimal_returnsSuccessLine() {
        let dayData = TestDataBuilder.makeOptimalDay()
        #expect(dayData.statusExplanation == expectLocalized("day_status_explanation.optimal"))
    }

    @Test("Three medium meals surface the multiple-medium reason under the poor header")
    func statusExplanation_poor_threeMediumMeals_includesMultipleMedium() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "A", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "B", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "C", quantity: .medium, satisfaction: .fifty))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.meals_multiple_medium")) == true)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_explanation.poor")) == true)
    }

    @Test("Any large meal surfaces the multiple-medium reason")
    func statusExplanation_poor_largeMeal_includesMultipleMedium() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "A", quantity: .large, satisfaction: .fifty))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.meals_multiple_medium")) == true)
    }

    @Test("Exactly two medium meals surface the two-medium reason under the moderate header")
    func statusExplanation_moderate_twoMediumMeals_includesTwoMedium() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "A", quantity: .medium, satisfaction: .fifty))
        dayData.addMeal(Meal(description: "B", quantity: .medium, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.meals_two_medium")) == true)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_explanation.moderate")) == true)
    }

    @Test("Zero water surfaces the water-none reason")
    func statusExplanation_poor_waterZero_includesWaterNone() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 0.0
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.water_none")) == true)
    }

    @Test("Low but non-zero water surfaces the water-low reason")
    func statusExplanation_poor_waterLow_includesWaterLow() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 0.5
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.water_low")) == true)
    }

    @Test("Water between 1.0 and 1.8 surfaces the water-moderate reason")
    func statusExplanation_moderate_waterModerate_includesWaterModerate() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 1.5
        dayData.mood = .good

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.water_moderate")) == true)
    }

    @Test(
        "The water reason switches at the 1.0 L threshold",
        arguments: [(0.99, "day_status_reason.water_low"), (1.0, "day_status_reason.water_moderate")]
    )
    func statusExplanation_atLowWaterThreshold_namesWaterReason(water: Double, expectedKey: String) {
        #expect(makeDay(water: water).statusExplanation?.contains(expectLocalized(expectedKey)) == true)
    }

    @Test("Water at 1.8 L gives no water reason")
    func statusExplanation_atOptimalWaterThreshold_omitsWaterReason() throws {
        let dayData = makeDay(water: 1.8, mood: .neutral)

        #expect(dayData.status == .moderate)
        let explanation = try #require(dayData.statusExplanation)
        for key in ["day_status_reason.water_none", "day_status_reason.water_low", "day_status_reason.water_moderate"] {
            #expect(!explanation.contains(expectLocalized(key)))
        }
    }

    @Test("Water that isn't a number is not optimal, so an otherwise optimal day falls back to poor")
    func status_isPoorFallback_whenWaterIsNotANumber() {
        #expect(makeDay(water: .nan).status == .poor)
    }

    @Test("A 29-minute workout surfaces the workout-insufficient reason")
    func statusExplanation_belowWorkoutThreshold_namesWorkoutInsufficient() {
        let dayData = makeDay(workoutMinutes: 29)

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.workout_insufficient")) == true)
    }

    @Test("A 30-minute workout gives no workout reason")
    func statusExplanation_atWorkoutThreshold_omitsWorkoutReason() throws {
        let dayData = makeDay(workoutMinutes: 30, mood: .neutral)

        #expect(dayData.status == .moderate)
        let explanation = try #require(dayData.statusExplanation)
        for key in ["day_status_reason.workout_none", "day_status_reason.workout_insufficient"] {
            #expect(!explanation.contains(expectLocalized(key)))
        }
    }

    @Test("No workouts surface the workout-none reason")
    func statusExplanation_moderate_noWorkout_includesWorkoutNone() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.water = 1.5
        dayData.mood = .good

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.workout_none")) == true)
    }

    @Test("A short workout surfaces the workout-insufficient reason")
    func statusExplanation_moderate_shortWorkout_includesWorkoutInsufficient() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Stretch", duration: Workout.Duration(minutes: 10)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.workout_insufficient")) == true)
    }

    @Test("A neutral mood surfaces the mood-neutral reason")
    func statusExplanation_moderate_neutralMood_includesMoodNeutral() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .neutral

        #expect(dayData.status == .moderate)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.mood_neutral")) == true)
    }

    @Test("A sad mood surfaces the mood-sad reason")
    func statusExplanation_poor_sadMood_includesMoodSad() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .sad

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.mood_sad")) == true)
    }

    @Test("Missing water counts as none and surfaces the water-none reason under the poor header")
    func statusExplanation_poor_waterNil_includesWaterNone() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_explanation.poor")) == true)
        #expect(dayData.statusExplanation?.contains(expectLocalized("day_status_reason.water_none")) == true)
    }

    @Test("A poor fallback day with no specific reasons ends with just the header and a period")
    func statusExplanation_poorFallback_withoutReasons_endsWithPeriodOnly() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        // No meals → not optimal; water ≥ 1.8, workout ≥ 30, good mood → neither poor nor moderate → poor fallback.
        dayData.water = 2.0
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.mood = .good

        #expect(dayData.status == .poor)
        #expect(dayData.statusExplanation == expectLocalized("day_status_explanation.poor") + ".")
    }

    @Test("Water at exactly 1.8 L is not moderate, so a day with no meals falls back to poor")
    func status_isPoorFallback_whenNoMealsAndWaterAtOptimalThreshold() {
        let dayData = TestDataBuilder.makeDayData(
            workouts: [Workout(description: "Run", duration: Workout.Duration(minutes: 30))],
            water: 1.8,
            mood: .good
        )

        #expect(dayData.status == .poor)
    }

    @Test("A poor day with reasons joins them after the header and ends with a period")
    func statusExplanation_poor_joinsReasonsWithHeaderAndPeriod() throws {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "A", quantity: .large, satisfaction: .fifty))
        dayData.water = 0.0
        dayData.mood = .sad

        #expect(dayData.status == .poor)
        let explanation = try #require(dayData.statusExplanation)
        #expect(explanation.hasPrefix(expectLocalized("day_status_explanation.poor") + ": "))
        #expect(explanation.hasSuffix("."))
    }
}
