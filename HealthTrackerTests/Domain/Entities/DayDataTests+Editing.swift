//
//  DayDataTests+Editing.swift
//  HealthTrackerTests
//
//  DayData meal and workout add, update, remove and move operations.
//

import Foundation
@testable import HealthTracker
import Testing

extension DayDataTests {
    // MARK: - Meal CRUD Operations

    @Test func addMeal_increasesMealCount() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)

        dayData.addMeal(meal)

        #expect(dayData.meals.count == 1)
        #expect(dayData.meals.first?.description == "Breakfast")
    }

    @Test func addMeal_preservesExistingMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal1 = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        let meal2 = Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)

        dayData.addMeal(meal1)
        dayData.addMeal(meal2)

        #expect(dayData.meals.count == 2)
        #expect(dayData.meals[0].description == "Breakfast")
        #expect(dayData.meals[1].description == "Lunch")
    }

    @Test func updateMeal_modifiesMealProperties() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let originalMeal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        dayData.addMeal(originalMeal)

        var updatedMeal = originalMeal
        updatedMeal.quantity = .large
        updatedMeal.satisfaction = .hundred
        dayData.updateMeal(updatedMeal)

        #expect(dayData.meals.count == 1)
        #expect(dayData.meals.first?.id == originalMeal.id)
        #expect(dayData.meals.first?.quantity == .large)
        #expect(dayData.meals.first?.satisfaction == .hundred)
    }

    @Test func updateMeal_doesNothing_whenMealNotFound() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        dayData.addMeal(meal)

        let nonExistentMeal = Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)
        dayData.updateMeal(nonExistentMeal)

        #expect(dayData.meals.count == 1)
        #expect(dayData.meals.first?.description == "Breakfast")
    }

    @Test func removeMeal_removesMealById() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        dayData.addMeal(meal)

        dayData.removeMeal(id: meal.id)

        #expect(dayData.meals.isEmpty)
    }

    @Test func removeMeal_preservesOtherMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal1 = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        let meal2 = Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)
        dayData.addMeal(meal1)
        dayData.addMeal(meal2)

        dayData.removeMeal(id: meal1.id)

        #expect(dayData.meals.count == 1)
        #expect(dayData.meals.first?.description == "Lunch")
    }

    @Test func removeMeal_doesNothing_whenMealNotFound() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        dayData.addMeal(meal)

        let nonExistentId = UUID()
        dayData.removeMeal(id: nonExistentId)

        #expect(dayData.meals.count == 1)
    }

    @Test func moveMeal_reordersMeals() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let meal1 = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        let meal2 = Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)
        let meal3 = Meal(description: "Dinner", quantity: .small, satisfaction: .fifty)
        dayData.addMeal(meal1)
        dayData.addMeal(meal2)
        dayData.addMeal(meal3)

        dayData.moveMeal(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        #expect(dayData.meals.map(\.id) == [meal3.id, meal1.id, meal2.id])
    }

    // MARK: - Workout CRUD Operations

    @Test func addWorkout_increasesWorkoutCount() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout = Workout(description: "Morning run", duration: Workout.Duration(minutes: 30))

        dayData.addWorkout(workout)

        #expect(dayData.workouts.count == 1)
        #expect(dayData.workouts.first?.description == "Morning run")
    }

    @Test func addWorkout_preservesExistingWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout1 = Workout(description: "Morning run", duration: Workout.Duration(minutes: 30))
        let workout2 = Workout(description: "Evening gym", duration: Workout.Duration(minutes: 60))

        dayData.addWorkout(workout1)
        dayData.addWorkout(workout2)

        #expect(dayData.workouts.count == 2)
        #expect(dayData.workouts[0].description == "Morning run")
        #expect(dayData.workouts[1].description == "Evening gym")
    }

    @Test func updateWorkout_modifiesWorkoutProperties() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let originalWorkout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        dayData.addWorkout(originalWorkout)

        var updatedWorkout = originalWorkout
        updatedWorkout.duration = Workout.Duration(minutes: 60)
        updatedWorkout.description = "Long run"
        dayData.updateWorkout(updatedWorkout)

        #expect(dayData.workouts.count == 1)
        #expect(dayData.workouts.first?.id == originalWorkout.id)
        #expect(dayData.workouts.first?.duration == Workout.Duration(minutes: 60))
        #expect(dayData.workouts.first?.description == "Long run")
    }

    @Test func updateWorkout_doesNothing_whenWorkoutNotFound() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        dayData.addWorkout(workout)

        let nonExistentWorkout = Workout(description: "Gym", duration: Workout.Duration(minutes: 60))
        dayData.updateWorkout(nonExistentWorkout)

        #expect(dayData.workouts.count == 1)
        #expect(dayData.workouts.first?.description == "Run")
    }

    @Test func removeWorkout_removesWorkoutById() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        dayData.addWorkout(workout)

        dayData.removeWorkout(id: workout.id)

        #expect(dayData.workouts.isEmpty)
    }

    @Test func removeWorkout_preservesOtherWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout1 = Workout(description: "Morning run", duration: Workout.Duration(minutes: 30))
        let workout2 = Workout(description: "Evening gym", duration: Workout.Duration(minutes: 60))
        dayData.addWorkout(workout1)
        dayData.addWorkout(workout2)

        dayData.removeWorkout(id: workout1.id)

        #expect(dayData.workouts.count == 1)
        #expect(dayData.workouts.first?.description == "Evening gym")
    }

    @Test func removeWorkout_doesNothing_whenWorkoutNotFound() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        dayData.addWorkout(workout)

        let nonExistentId = UUID()
        dayData.removeWorkout(id: nonExistentId)

        #expect(dayData.workouts.count == 1)
    }

    @Test func moveWorkout_reordersWorkouts() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout1 = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        let workout2 = Workout(description: "Gym", duration: Workout.Duration(minutes: 60))
        let workout3 = Workout(description: "Swim", duration: Workout.Duration(minutes: 45))
        dayData.addWorkout(workout1)
        dayData.addWorkout(workout2)
        dayData.addWorkout(workout3)

        dayData.moveWorkout(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        #expect(dayData.workouts.map(\.id) == [workout3.id, workout1.id, workout2.id])
    }

    // MARK: - Reorder Edge Cases

    @Test("Moving an element down to the end reinserts it last")
    func moveMeal_movesElementDown_toEnd() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let mealA = makeSmallMeal("A")
        let mealB = makeSmallMeal("B")
        let mealC = makeSmallMeal("C")
        dayData.addMeal(mealA)
        dayData.addMeal(mealB)
        dayData.addMeal(mealC)

        dayData.moveMeal(fromOffsets: IndexSet(integer: 0), toOffset: 3)

        #expect(dayData.meals.map(\.id) == [mealB.id, mealC.id, mealA.id])
    }

    @Test("Moving an element up shifts it toward the front")
    func moveMeal_movesElementUp() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let mealA = makeSmallMeal("A")
        let mealB = makeSmallMeal("B")
        let mealC = makeSmallMeal("C")
        dayData.addMeal(mealA)
        dayData.addMeal(mealB)
        dayData.addMeal(mealC)

        dayData.moveMeal(fromOffsets: IndexSet(integer: 1), toOffset: 0)

        #expect(dayData.meals.map(\.id) == [mealB.id, mealA.id, mealC.id])
    }

    @Test("Moving an element to its own offset keeps the order")
    func moveMeal_keepsOrder_whenMovedToOwnOffset() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let mealA = makeSmallMeal("A")
        let mealB = makeSmallMeal("B")
        let mealC = makeSmallMeal("C")
        dayData.addMeal(mealA)
        dayData.addMeal(mealB)
        dayData.addMeal(mealC)

        dayData.moveMeal(fromOffsets: IndexSet(integer: 1), toOffset: 1)

        #expect(dayData.meals.map(\.id) == [mealA.id, mealB.id, mealC.id])
    }

    @Test("Moving a multi-selection preserves the selected order")
    func moveMeal_movesMultipleSelection() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let mealA = makeSmallMeal("A")
        let mealB = makeSmallMeal("B")
        let mealC = makeSmallMeal("C")
        dayData.addMeal(mealA)
        dayData.addMeal(mealB)
        dayData.addMeal(mealC)

        dayData.moveMeal(fromOffsets: IndexSet([0, 1]), toOffset: 3)

        #expect(dayData.meals.map(\.id) == [mealC.id, mealA.id, mealB.id])
    }

    @Test("Moving a workout to the front reorders correctly")
    func moveWorkout_movesToFront() {
        var dayData = DayData(date: TestDataBuilder.fixedDate)
        let workout1 = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        let workout2 = Workout(description: "Gym", duration: Workout.Duration(minutes: 60))
        let workout3 = Workout(description: "Swim", duration: Workout.Duration(minutes: 45))
        dayData.addWorkout(workout1)
        dayData.addWorkout(workout2)
        dayData.addWorkout(workout3)

        dayData.moveWorkout(fromOffsets: IndexSet(integer: 1), toOffset: 0)

        #expect(dayData.workouts.map(\.id) == [workout2.id, workout1.id, workout3.id])
    }
}
