//
//  MainViewModel.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import Foundation

/// ViewModel for the main health tracking view.
/// Extracts business logic from the view and coordinates with use cases.
@Observable
final class MainViewModel {
    // MARK: - Dependencies

    private let loadUseCase: LoadDayDataUseCase
    private let saveUseCase: SaveDayDataUseCase
    private let cancelNotificationsUseCase: CancelNotificationsUseCase
    private let logger: LoggerProtocol
    private let now: () -> Date

    // MARK: - State

    private(set) var days: [DayData] = []
    var selectedDate: Date {
        didSet {
            ensureDayDataExists(for: selectedDate)
        }
    }

    /// The start of the current day. Each load reads it from the clock again, and `MainView` loads at midnight
    /// and on every return to the foreground, so an app that stays alive past midnight moves on. While an entry
    /// is open it keeps its value, and moves on with the load after it closes.
    private(set) var today: Date

    /// Set when the last change wasn't saved, so the screen can tell the user; the alert clears it.
    var saveFailed = false

    /// The reminder cancellation the last written save started, so a caller can await what is
    /// otherwise fire-and-forget. `nil` until a save writes.
    @ObservationIgnored private(set) var reminderCancellation: Task<Void, Never>?

    // MARK: - Computed Properties

    /// Returns the day data for the currently selected date.
    var currentDayData: DayData? {
        days.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    /// Returns the index of the current day data in the days array.
    private var currentDayIndex: Int? {
        days.firstIndex { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    /// Returns the status explanation for the currently selected day.
    var currentDayExplanation: String? {
        currentDayData?.statusExplanation
    }

    /// Returns the day status for the currently selected day.
    var currentDayStatus: DayStatus {
        currentDayData?.status ?? .noData
    }

    // MARK: - Initialization

    init(
        loadUseCase: LoadDayDataUseCase,
        saveUseCase: SaveDayDataUseCase,
        cancelNotificationsUseCase: CancelNotificationsUseCase,
        logger: LoggerProtocol = LoggerFactory.presentationLogger(category: "MainViewModel"),
        now: @escaping () -> Date = Date.init
    ) {
        self.loadUseCase = loadUseCase
        self.saveUseCase = saveUseCase
        self.cancelNotificationsUseCase = cancelNotificationsUseCase
        self.logger = logger
        self.now = now
        let currentDate = now()
        today = Calendar.current.startOfDay(for: currentDate)
        selectedDate = currentDate
    }

    /// Convenience initializer with default dependencies.
    convenience init(
        // The production composition root: the one place Presentation builds Data types.
        // swiftlint:disable:next presentation_no_data_layer
        repository: HealthDataRepositoryProtocol = HealthDataRepository(),
        // swiftlint:disable:next presentation_no_data_layer
        notificationService: NotificationServiceProtocol = NotificationService()
    ) {
        self.init(
            loadUseCase: LoadDayDataUseCase(
                repository: repository,
                logger: LoggerFactory.domainLogger(category: "Data.Load")
            ),
            saveUseCase: SaveDayDataUseCase(
                repository: repository,
                logger: LoggerFactory.domainLogger(category: "Data.Save")
            ),
            cancelNotificationsUseCase: CancelNotificationsUseCase(
                notificationService: notificationService,
                logger: LoggerFactory.domainLogger(category: "Notifications.Cancel")
            )
        )
    }

    // MARK: - Public Methods

    /// Loads initial data from storage.
    /// Converts `RecordedDayData` from the persistence layer back to `DayData` for in-memory use.
    /// - Parameter isEditing: Whether a meal or workout is being entered. A new day then waits for the next
    ///   load, so the entry is saved on the day it was opened for.
    func loadData(isEditing: Bool = false) {
        logger.debug("Loading day data from storage")
        if !isEditing { moveToCurrentDay() }
        days = loadUseCase.execute().map(\.dayData)
        ensureDayDataExists(for: selectedDate)
        logger.info("Loaded \(days.count) day(s) from storage")
    }

    // MARK: - Water Management

    /// Updates water intake for the current day, saving only when the stored total changes.
    /// - Parameter value: The new water intake value in liters.
    func updateWater(_ value: Double) {
        changeCurrentDay("update water") { $0.setWater(liters: value) }
    }

    /// Creates a binding-compatible getter/setter for water intake.
    var waterIntake: Double {
        get { currentDayData?.water ?? 0 }
        set { updateWater(newValue) }
    }

    // MARK: - Mood Management

    /// Updates mood for the current day.
    /// - Parameter mood: The new mood value.
    func updateMood(_ mood: Mood) {
        changeCurrentDay("update mood") { $0.mood = mood }
    }

    // MARK: - Meal Management

    /// Adds a new meal to the current day.
    /// - Parameter meal: The meal to add.
    func addMeal(_ meal: Meal) {
        changeCurrentDay("add meal") { $0.addMeal(meal) }
    }

    /// Updates an existing meal.
    /// - Parameter meal: The updated meal data.
    func updateMeal(_ meal: Meal) {
        changeCurrentDay("update meal") { $0.updateMeal(meal) }
    }

    /// Retrieves a meal by ID for editing.
    /// - Parameter id: The meal's unique identifier.
    /// - Returns: The meal if found, nil otherwise.
    func meal(withId id: UUID) -> Meal? {
        currentDayData?.meals.first { $0.id == id }
    }

    /// Deletes a meal by ID from the current day.
    /// - Parameter id: The meal's unique identifier.
    func deleteMeal(withId id: UUID) {
        changeCurrentDay("delete meal") { $0.removeMeal(id: id) }
    }

    /// Reorders meals within the current day.
    /// - Parameters:
    ///   - source: The offsets of the meals being moved.
    ///   - destination: The offset to move the meals to.
    func moveMeal(fromOffsets source: IndexSet, toOffset destination: Int) {
        changeCurrentDay("move meal") { $0.moveMeal(fromOffsets: source, toOffset: destination) }
    }

    // MARK: - Workout Management

    /// Adds a new workout to the current day.
    /// - Parameter workout: The workout to add.
    func addWorkout(_ workout: Workout) {
        changeCurrentDay("add workout") { $0.addWorkout(workout) }
    }

    /// Updates an existing workout.
    /// - Parameter workout: The updated workout data.
    func updateWorkout(_ workout: Workout) {
        changeCurrentDay("update workout") { $0.updateWorkout(workout) }
    }

    /// Retrieves a workout by ID for editing.
    /// - Parameter id: The workout's unique identifier.
    /// - Returns: The workout if found, nil otherwise.
    func workout(withId id: UUID) -> Workout? {
        currentDayData?.workouts.first { $0.id == id }
    }

    /// Deletes a workout by ID from the current day.
    /// - Parameter id: The workout's unique identifier.
    func deleteWorkout(withId id: UUID) {
        changeCurrentDay("delete workout") { $0.removeWorkout(id: id) }
    }

    /// Reorders workouts within the current day.
    /// - Parameters:
    ///   - source: The offsets of the workouts being moved.
    ///   - destination: The offset to move the workouts to.
    func moveWorkout(fromOffsets source: IndexSet, toOffset destination: Int) {
        changeCurrentDay("move workout") { $0.moveWorkout(fromOffsets: source, toOffset: destination) }
    }

    // MARK: - Private Methods

    /// Reads today from the clock. A selection on today follows it, so the next entry lands on the new day;
    /// a past day the user chose stays selected.
    private func moveToCurrentDay() {
        let currentDate = now()
        // Compares instants, since a new time zone can split them into two days. Follows the time too: a day's
        // first entry saves it, and a day saved at midnight shows as the day before in a time zone further west
        if selectedDate >= today { selectedDate = currentDate }
        today = Calendar.current.startOfDay(for: currentDate)
    }

    /// Applies `change` to the selected day and saves; `action` names the change in the logs.
    private func changeCurrentDay(_ action: String, _ change: (inout DayData) -> Void) {
        guard let index = currentDayIndex else {
            logger.error("Failed to \(action): no current day data")
            return
        }
        let before = days[index]
        change(&days[index])
        guard days[index] != before else { return }
        persistChanges()
        logger.info("Did \(action)")
    }

    /// Ensures day data exists in memory for the given date, creating it if necessary.
    /// Does NOT persist the empty entry — only non-empty days are written to storage.
    private func ensureDayDataExists(for date: Date) {
        let dateExists = days.contains { Calendar.current.isDate($0.date, inSameDayAs: date) }

        if !dateExists {
            days.append(DayData(date: date))
        }
    }

    /// Persists the current state to storage.
    /// Parses `DayData` to `RecordedDayData`, filtering out empty entries by construction.
    private func persistChanges() {
        logger.debug("Persisting changes to storage")
        let recordedDays = days.compactMap(RecordedDayData.init)
        guard saveUseCase.execute(days: recordedDays) else {
            // Show what is stored, so the user can try again, and keep today's reminders
            saveFailed = true
            loadData()
            return
        }

        // Cancel notifications after successful save (NOTIF-11, NOTIF-12)
        // Fire-and-forget: don't await, don't block save flow
        reminderCancellation = Task {
            await cancelNotificationsUseCase.execute()
            logger.debug("Notification cancellation triggered after save")
        }
    }
}
