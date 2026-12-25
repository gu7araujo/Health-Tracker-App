//
//  MainViewModelMealWorkoutTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct MainViewModelMealWorkoutTests {
    private func createViewModel(
        notificationService mockNotificationService: MockNotificationService = MockNotificationService()
    ) -> (viewModel: MainViewModel, mockRepository: MockHealthDataRepository) {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let viewModel = MainViewModel(
            loadUseCase: LoadDayDataUseCase(repository: mockRepository, logger: mockLogger),
            saveUseCase: SaveDayDataUseCase(repository: mockRepository, logger: mockLogger),
            cancelNotificationsUseCase: CancelNotificationsUseCase(
                notificationService: mockNotificationService, logger: mockLogger
            ),
            logger: mockLogger
        )
        return (viewModel, mockRepository)
    }

    @Test func addMeal_addsToCurrentDay() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        viewModel.addMeal(meal)
        #expect(viewModel.currentDayData?.meals.count == 1)
        #expect(viewModel.currentDayData?.meals.first?.description == "Breakfast")
        #expect(mockRepository.savedDay?.dayData.meals == [meal])
    }

    /// The notification-cancel XPC can block for minutes on a cold `usernotificationsd`;
    /// it must never run on the main thread, or the first save freezes the UI.
    @Test func addMeal_cancelsNotificationsOffMainThread() async throws {
        let mockNotificationService = MockNotificationService()
        let (viewModel, mockRepository) = createViewModel(notificationService: mockNotificationService)
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))

        let cancellation = try #require(viewModel.reminderCancellation)
        await cancellation.value

        #expect(mockNotificationService.cancelNotificationsRanOnMainThread == false)
    }

    @Test func addMeal_whenSaveDoesNotWrite_reportsItAndShowsTheStoredDay() {
        let (viewModel, mockRepository) = createViewModel()
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        mockRepository.saveResult = false

        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))

        #expect(viewModel.saveFailed)
        #expect(viewModel.currentDayData?.meals.isEmpty == true)
    }

    @Test func addMeal_whenSaveDoesNotWrite_keepsReminders() async throws {
        let mockNotificationService = MockNotificationService()
        let (viewModel, mockRepository) = createViewModel(notificationService: mockNotificationService)
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        mockRepository.saveResult = false
        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        #expect(viewModel.reminderCancellation == nil)

        // A later save that writes cancels reminders once: the failed save cancelled none
        mockRepository.saveResult = true
        viewModel.addMeal(Meal(description: "Lunch", quantity: .small, satisfaction: .fifty))
        let cancellation = try #require(viewModel.reminderCancellation)
        await cancellation.value

        #expect(mockNotificationService.cancelNotificationsIdentifiers.count == 1)
    }

    @Test func addMeal_whenSaveWrites_reportsNoFailure() {
        let (viewModel, _) = createViewModel()
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate

        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))

        #expect(!viewModel.saveFailed)
    }

    @Test func addMeal_withMultipleItems_preservesItems() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let meal = Meal(items: ["Rice", "Beans", "Chicken"], quantity: .medium, satisfaction: .eighty)
        viewModel.addMeal(meal)
        let result = viewModel.meal(withId: meal.id)
        #expect(result?.items == ["Rice", "Beans", "Chicken"])
        #expect(result?.description == "Rice, Beans, Chicken")
    }

    @Test func updateMeal_modifiesExistingMeal() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let originalMeal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        viewModel.addMeal(originalMeal)
        var updatedMeal = originalMeal
        updatedMeal.quantity = .large
        viewModel.updateMeal(updatedMeal)
        #expect(viewModel.currentDayData?.meals.count == 1)
        #expect(viewModel.currentDayData?.meals.first?.quantity == .large)
    }

    @Test func meal_withId_returnsCorrectMeal() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        viewModel.addMeal(meal)
        let result = viewModel.meal(withId: meal.id)
        #expect(result?.id == meal.id)
        #expect(result?.description == "Breakfast")
    }

    @Test func meal_withId_returnsNil_whenNotFound() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        #expect(viewModel.meal(withId: UUID()) == nil)
    }

    @Test func deleteMeal_withId_removesMeal() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        viewModel.addMeal(meal)
        viewModel.deleteMeal(withId: meal.id)
        #expect(viewModel.currentDayData?.meals.isEmpty == true)
    }

    @Test func moveMeal_reordersItems() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let meal1 = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        let meal2 = Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)
        let meal3 = Meal(description: "Dinner", quantity: .small, satisfaction: .fifty)
        viewModel.addMeal(meal1)
        viewModel.addMeal(meal2)
        viewModel.addMeal(meal3)

        viewModel.moveMeal(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        #expect(viewModel.currentDayData?.meals.map(\.id) == [meal3.id, meal1.id, meal2.id])
    }

    @Test func addWorkout_addsToCurrentDay() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        viewModel.addWorkout(workout)
        #expect(viewModel.currentDayData?.workouts.count == 1)
        #expect(viewModel.currentDayData?.workouts.first?.description == "Run")
        #expect(mockRepository.savedDay?.dayData.workouts == [workout])
    }

    @Test func updateWorkout_modifiesExistingWorkout() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let original = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        viewModel.addWorkout(original)
        var updated = original
        updated.duration = Workout.Duration(minutes: 60)
        viewModel.updateWorkout(updated)
        #expect(viewModel.currentDayData?.workouts.first?.duration == Workout.Duration(minutes: 60))
    }

    @Test func addWorkout_preservesIntensity() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let workout = Workout(description: "Sprint", duration: Workout.Duration(minutes: 20), intensity: .high)
        viewModel.addWorkout(workout)
        #expect(viewModel.currentDayData?.workouts.first?.intensity == .high)
    }

    @Test func updateWorkout_modifiesIntensity() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let original = Workout(description: "Yoga", duration: Workout.Duration(minutes: 30), intensity: .low)
        viewModel.addWorkout(original)
        var updated = original
        updated.intensity = .high
        viewModel.updateWorkout(updated)
        #expect(viewModel.currentDayData?.workouts.first?.intensity == .high)
    }

    @Test func workout_withId_returnsCorrectWorkout() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        viewModel.addWorkout(workout)
        let result = viewModel.workout(withId: workout.id)
        #expect(result?.id == workout.id)
        #expect(result?.description == "Run")
    }

    @Test func workout_withId_returnsNil_whenNotFound() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        #expect(viewModel.workout(withId: UUID()) == nil)
    }

    @Test func deleteWorkout_withId_removesWorkout() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        viewModel.addWorkout(workout)
        viewModel.deleteWorkout(withId: workout.id)
        #expect(viewModel.currentDayData?.workouts.isEmpty == true)
    }

    @Test func moveWorkout_reordersItems() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let workout1 = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        let workout2 = Workout(description: "Gym", duration: Workout.Duration(minutes: 60))
        let workout3 = Workout(description: "Swim", duration: Workout.Duration(minutes: 45))
        viewModel.addWorkout(workout1)
        viewModel.addWorkout(workout2)
        viewModel.addWorkout(workout3)

        viewModel.moveWorkout(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        #expect(viewModel.currentDayData?.workouts.map(\.id) == [workout3.id, workout1.id, workout2.id])
    }

    @Test func multipleOperations_maintainConsistentState() {
        let (viewModel, _) = createViewModel()
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(2.0)
        viewModel.updateMood(.good)
        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        viewModel.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        let current = viewModel.currentDayData
        #expect(current?.water == 2.0)
        #expect(current?.mood == .good)
        #expect(current?.meals.count == 1)
        #expect(current?.workouts.count == 1)
    }
}

/// A meal or workout op aimed at an unknown id, or a move to the row's own offset: none changes the day.
enum NoOpDayChange: CaseIterable {
    case updateMeal, deleteMeal, moveMeal, updateWorkout, deleteWorkout, moveWorkout
}

extension MainViewModelMealWorkoutTests {
    @Test(arguments: NoOpDayChange.allCases)
    func noOpChange_skipsSave(_ change: NoOpDayChange) throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.addMeal(Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty))
        viewModel.addWorkout(Workout(description: "Run", duration: Workout.Duration(minutes: 30)))
        let before = try #require(viewModel.currentDayData)
        mockRepository.saveCalledWithDays = nil

        switch change {
        case .updateMeal: viewModel.updateMeal(Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty))
        case .deleteMeal: viewModel.deleteMeal(withId: UUID())
        case .moveMeal: viewModel.moveMeal(fromOffsets: IndexSet(integer: 0), toOffset: 0)
        case .updateWorkout: viewModel.updateWorkout(Workout(description: "Gym", duration: .init(minutes: 60)))
        case .deleteWorkout: viewModel.deleteWorkout(withId: UUID())
        case .moveWorkout: viewModel.moveWorkout(fromOffsets: IndexSet(integer: 0), toOffset: 0)
        }

        #expect(viewModel.currentDayData == before)
        #expect(mockRepository.saveCalledWithDays == nil)
    }
}

/// A meal or workout op that changes a day holding two meals and two workouts.
enum DayChange: CaseIterable {
    case addMeal, updateMeal, deleteMeal, moveMeal, addWorkout, updateWorkout, deleteWorkout, moveWorkout
}

extension MainViewModelMealWorkoutTests {
    /// The day on screen is the day stored, so a restart shows the change.
    @Test(arguments: DayChange.allCases)
    func change_savesTheChangedDay(_ change: DayChange) throws {
        let (viewModel, mockRepository) = createViewModel()
        let meal = Meal(description: "Breakfast", quantity: .small, satisfaction: .fifty)
        let workout = Workout(description: "Run", duration: Workout.Duration(minutes: 30))
        let before = TestDataBuilder.makeDayData(
            meals: [meal, Meal(description: "Lunch", quantity: .medium, satisfaction: .eighty)],
            workouts: [workout, Workout(description: "Gym", duration: Workout.Duration(minutes: 60))]
        )
        let recorded = try #require(TestDataBuilder.makeRecordedDayData(from: before))
        mockRepository.loadAllDaysResult = [recorded]
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.loadData()

        switch change {
        case .addMeal: viewModel.addMeal(Meal(description: "Dinner", quantity: .small, satisfaction: .fifty))
        case .updateMeal:
            var updated = meal
            updated.quantity = .large
            viewModel.updateMeal(updated)
        case .deleteMeal: viewModel.deleteMeal(withId: meal.id)
        case .moveMeal: viewModel.moveMeal(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        case .addWorkout: viewModel.addWorkout(Workout(description: "Swim", duration: Workout.Duration(minutes: 45)))
        case .updateWorkout:
            var updated = workout
            updated.intensity = .high
            viewModel.updateWorkout(updated)
        case .deleteWorkout: viewModel.deleteWorkout(withId: workout.id)
        case .moveWorkout: viewModel.moveWorkout(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        }

        let saved = try #require(mockRepository.savedDay?.dayData)
        #expect(saved != before)
        #expect(saved == viewModel.currentDayData)
    }
}

extension MainViewModelMealWorkoutTests {
    /// The save replaces the whole data file, so it must carry every stored day, not only the changed one.
    @Test func addMeal_savesTheOtherStoredDaysUnchanged() throws {
        let (viewModel, mockRepository) = createViewModel()
        let dayBefore = try #require(
            TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDate.addingTimeInterval(-86400))
        )
        let selectedDay = try #require(TestDataBuilder.makeRecordedPoorDay(date: TestDataBuilder.fixedDate))
        let dayAfter = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [dayBefore, selectedDay, dayAfter]
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.loadData()

        viewModel.addMeal(Meal(description: "Dinner", quantity: .small, satisfaction: .fifty))

        let saved = try #require(mockRepository.saveCalledWithDays)
        #expect(saved.count == 3)
        #expect(saved.first { $0.id == dayBefore.id } == dayBefore)
        #expect(saved.first { $0.id == dayAfter.id } == dayAfter)
        #expect(saved.first { $0.id == selectedDay.id }?.dayData == viewModel.currentDayData)
    }
}
