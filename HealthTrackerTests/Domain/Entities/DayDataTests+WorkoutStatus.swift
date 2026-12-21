//
//  DayDataTests+WorkoutStatus.swift
//  HealthTrackerTests
//
//  DayData.status: how workout minutes, summed across the day, decide the tier.
//

import Foundation
@testable import HealthTracker
import Testing

extension DayDataTests {
    // MARK: - Workout Duration Status Tests

    @Test("Optimal status requires at least 30 minutes of workout")
    func status_isNotOptimal_whenWorkoutsBelowThirtyMinutes() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Quick walk", duration: Workout.Duration(minutes: 15)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status != .optimal)
        #expect(dayData.status == .moderate) // Should be moderate due to low workout duration
    }

    @Test("Optimal status with exactly 30 minutes of workout")
    func status_isOptimal_withExactlyThirtyMinutesWorkout() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .optimal)
    }

    @Test("Optimal status with multiple workouts totaling 30+ minutes")
    func status_isOptimal_withMultipleWorkoutsTotalingThirtyPlus() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Morning walk", duration: Workout.Duration(minutes: 15)))
        dayData.addWorkout(Workout(description: "Evening walk", duration: Workout.Duration(minutes: 15)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .optimal)
    }

    @Test("Moderate status with no workouts")
    func status_isModerate_withNoWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .moderate) // Moderate due to no workouts (< 30 min)
    }

    @Test("Moderate status with workouts below 30 minutes")
    func status_isModerate_withWorkoutsBelowThirty() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Quick stretch", duration: Workout.Duration(minutes: 10)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .moderate)
    }

    @Test("Poor status ignores workout duration")
    func status_isPoor_regardlessOfWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Breakfast", quantity: .medium, satisfaction: .hundred))
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .hundred))
        dayData.addMeal(Meal(description: "Dinner", quantity: .medium, satisfaction: .hundred))
        // Even with long workout
        dayData.addWorkout(Workout(description: "Long run", duration: Workout.Duration(minutes: 120)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .poor) // Poor due to 3+ medium meals
    }

    @Test("One medium meal with optimal workout is optimal")
    func status_isOptimal_withOneMediumMealAndGoodWorkout() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 60)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .optimal) // 1 medium meal is allowed for optimal
    }

    @Test("Missing water counts as below 1.0L and wins over a moderate signal")
    func status_isPoor_whenWaterNilAndOtherwiseModerate() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Stretch", duration: Workout.Duration(minutes: 10)))
        dayData.mood = .good

        #expect(dayData.status == .poor)
    }

    @Test("Missing water is poor even when every other category meets optimal")
    func status_isPoor_whenWaterNilAndOtherwiseOptimal() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(makeSmallMeal("A"))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        dayData.mood = .good

        #expect(dayData.status == .poor)
    }

    @Test("Any large meal triggers poor status")
    func status_isPoor_withAnyLargeMeal() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        dayData.addMeal(Meal(description: "Lunch", quantity: .large, satisfaction: .fifty))
        dayData.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 60)))
        dayData.water = 2.0
        dayData.mood = .good

        #expect(dayData.status == .poor) // Any large meal triggers poor
    }
}
