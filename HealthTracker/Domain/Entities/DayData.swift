//
//  DayData.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import Foundation

/// Represents all health tracking data for a single day.
/// This is the main aggregate entity that holds meals, workouts, water intake, and mood.
struct DayData: Codable, Equatable, Identifiable {
    var id: Date {
        date
    }

    let date: Date
    var meals: [Meal]
    var workouts: [Workout]
    var water: Double?
    var mood: Mood?

    init(
        date: Date,
        meals: [Meal] = [],
        workouts: [Workout] = [],
        water: Double? = nil,
        mood: Mood? = nil
    ) {
        self.date = date
        self.meals = meals
        self.workouts = workouts
        self.water = water
        self.mood = mood
    }

    // MARK: - Water Operations

    /// Sets the day's water total, clamped to the slider's 0–5 L range and rounded to 2 decimals, so a
    /// slider value just under the one shown (1.7999999999999998 for 1.8 L) is rated as shown.
    /// A 0 L total leaves water unrecorded.
    mutating func setWater(liters: Double) {
        let total = (min(max(liters, 0), 5) * 100).rounded() / 100
        water = total > 0 ? total : nil
    }

    /// Adds to the day's water total, with the same clamping and rounding as `setWater(liters:)`.
    mutating func addWater(liters: Double) {
        setWater(liters: (water ?? 0) + liters)
    }

    // MARK: - Meal Operations

    mutating func addMeal(_ meal: Meal) {
        meals.append(meal)
    }

    mutating func updateMeal(_ meal: Meal) {
        guard let index = meals.firstIndex(where: { $0.id == meal.id }) else { return }
        meals[index] = meal
    }

    mutating func removeMeal(id: UUID) {
        meals.removeAll { $0.id == id }
    }

    mutating func moveMeal(fromOffsets source: IndexSet, toOffset destination: Int) {
        meals = Self.moving(meals, fromOffsets: source, toOffset: destination)
    }

    // MARK: - Workout Operations

    mutating func addWorkout(_ workout: Workout) {
        workouts.append(workout)
    }

    mutating func updateWorkout(_ workout: Workout) {
        guard let index = workouts.firstIndex(where: { $0.id == workout.id }) else { return }
        workouts[index] = workout
    }

    mutating func removeWorkout(id: UUID) {
        workouts.removeAll { $0.id == id }
    }

    mutating func moveWorkout(fromOffsets source: IndexSet, toOffset destination: Int) {
        workouts = Self.moving(workouts, fromOffsets: source, toOffset: destination)
    }

    // MARK: - Reordering Helper

    /// Reorders `array` by removing the elements at `source` and reinserting them at `destination`,
    /// matching SwiftUI's `onMove` offset semantics without depending on SwiftUI.
    private static func moving<Element>(
        _ array: [Element],
        fromOffsets source: IndexSet,
        toOffset destination: Int
    ) -> [Element] {
        let moved = source.map { array[$0] }
        var result = array
        for index in source.sorted(by: >) {
            result.remove(at: index)
        }
        let insertionIndex = destination - source.count(where: { $0 < destination })
        result.insert(contentsOf: moved, at: insertionIndex)
        return result
    }

    // MARK: - Status Computation

    // The rating's thresholds, read only through the signals below, so `status` and its explanation agree.

    /// Below this many liters, water is a poor signal.
    private static let minimumWater = 1.0
    /// From this many liters, water is optimal.
    private static let optimalWater = 1.8
    /// From this many minutes of workouts in total, workouts are optimal.
    private static let optimalWorkoutMinutes = 30

    /// Computes the health status for this day based on meals, water, workouts, and mood.
    var status: DayStatus {
        let categoriesCount = filledCategoriesCount

        // No data recorded
        guard categoriesCount > 0 else { return .noData }

        // Incomplete: only 1 category has data
        guard categoriesCount >= 2 else { return .incomplete }

        // 2-4 categories have data: evaluate status
        // Poor is checked first — any poor signal always wins
        if meetsPoorCriteria { return .poor }

        if meetsOptimalCriteria { return .optimal }

        if meetsModerateCriteria { return .moderate }

        // Fallback: has data but doesn't meet any specific criteria
        return .poor
    }

    /// Generates a localized explanation of why the day received its status.
    /// Returns nil for .noData and .incomplete statuses.
    var statusExplanation: String? {
        let currentStatus = status

        // No explanation for incomplete or no data
        guard currentStatus != .noData && currentStatus != .incomplete else {
            return nil
        }

        // Optimal status - all targets met
        if currentStatus == .optimal {
            return NSLocalizedString("day_status_explanation.optimal", comment: "")
        }

        // Collect reasons for moderate or poor status
        let reasons = [mealReason, waterReason, workoutReason, moodReason].compactMap(\.self)

        // Build final explanation
        let header = currentStatus == .moderate
            ? NSLocalizedString("day_status_explanation.moderate", comment: "")
            : NSLocalizedString("day_status_explanation.poor", comment: "")

        guard !reasons.isEmpty else {
            return header + "."
        }

        return "\(header): \(reasons.joined(separator: ", "))."
    }

    // MARK: - Status Reasons

    private var mealReason: String? {
        if hasPoorMeals { return NSLocalizedString("day_status_reason.meals_multiple_medium", comment: "") }
        return hasModerateMeals ? NSLocalizedString("day_status_reason.meals_two_medium", comment: "") : nil
    }

    private var waterReason: String? {
        if waterLiters == 0 { return NSLocalizedString("day_status_reason.water_none", comment: "") }
        if hasLowWater { return NSLocalizedString("day_status_reason.water_low", comment: "") }
        return hasModerateWater ? NSLocalizedString("day_status_reason.water_moderate", comment: "") : nil
    }

    private var workoutReason: String? {
        if totalWorkoutDuration == 0 { return NSLocalizedString("day_status_reason.workout_none", comment: "") }
        guard !hasOptimalWorkouts else { return nil }
        return NSLocalizedString("day_status_reason.workout_insufficient", comment: "")
    }

    private var moodReason: String? {
        switch mood {
        case .neutral: NSLocalizedString("day_status_reason.mood_neutral", comment: "")
        case .sad: NSLocalizedString("day_status_reason.mood_sad", comment: "")
        default: nil
        }
    }

    /// Counts how many of the 4 categories (meals, water, workouts, mood) have data.
    private var filledCategoriesCount: Int {
        var count = 0
        if !meals.isEmpty { count += 1 }
        if water != nil { count += 1 }
        if !workouts.isEmpty { count += 1 }
        if mood != nil { count += 1 }
        return count
    }

    /// Computes the total workout duration for this day in minutes.
    private var totalWorkoutDuration: Int {
        workouts.reduce(0) { $0 + $1.duration.minutes }
    }

    /// The number of medium meals (satiety ignored).
    private var mediumMealCount: Int {
        meals.count(where: { $0.quantity == .medium })
    }

    /// 3+ medium meals OR any large meal (satiety ignored).
    private var hasPoorMeals: Bool {
        mediumMealCount >= 3 || meals.contains { $0.quantity == .large }
    }

    /// Exactly 2 medium meals (satiety ignored).
    private var hasModerateMeals: Bool {
        mediumMealCount == 2
    }

    /// The day's water; missing water counts as none, which is a poor signal.
    private var waterLiters: Double {
        water ?? 0
    }

    /// Less than `minimumWater`.
    private var hasLowWater: Bool {
        waterLiters < Self.minimumWater
    }

    /// From `minimumWater` up to, not including, `optimalWater`.
    private var hasModerateWater: Bool {
        !hasLowWater && waterLiters < Self.optimalWater
    }

    /// At least `optimalWater`.
    private var hasOptimalWater: Bool {
        waterLiters >= Self.optimalWater
    }

    /// At least `optimalWorkoutMinutes` of workouts in total.
    private var hasOptimalWorkouts: Bool {
        totalWorkoutDuration >= Self.optimalWorkoutMinutes
    }

    /// Checks if all optimal (green) criteria are met.
    /// Requirements:
    /// - Meals: Only verySmall/small OR at most 1 medium meal (satiety ignored)
    /// - Water: `hasOptimalWater`
    /// - Workouts: `hasOptimalWorkouts`
    /// - Mood: good
    private var meetsOptimalCriteria: Bool {
        guard !meals.isEmpty else { return false }

        let smallMealCount = meals.count(where: { $0.quantity == .small || $0.quantity == .verySmall })

        // Allow only small/verySmall meals OR at most 1 medium meal (rest must be small/verySmall)
        let hasOptimalMeals = mediumMealCount <= 1 && (mediumMealCount + smallMealCount) == meals.count

        let hasGoodMood = mood == .good

        return hasOptimalMeals && hasOptimalWater && hasOptimalWorkouts && hasGoodMood
    }

    /// Checks if any moderate (yellow) criteria are met.
    /// Requirements (ANY one of):
    /// - Meals: Exactly 2 medium meals (satiety ignored)
    /// - Water: `hasModerateWater`
    /// - Workouts: less than `optimalWorkoutMinutes` in total
    /// - Mood: neutral
    private var meetsModerateCriteria: Bool {
        let hasNeutralMood = mood == .neutral

        return hasModerateMeals || hasModerateWater || !hasOptimalWorkouts || hasNeutralMood
    }

    /// Checks if any poor (red) criteria are met.
    /// Requirements (ANY one of):
    /// - Meals: 3+ medium meals OR any large meal (satiety ignored)
    /// - Water: `hasLowWater` (missing water counts as none)
    /// - Mood: sad
    /// Note: Workouts don't affect poor status
    private var meetsPoorCriteria: Bool {
        let badMood = mood == .sad

        return hasPoorMeals || hasLowWater || badMood
    }
}

/// Represents the type of health tracking section (meal or workout)
enum HealthSection: Equatable, Hashable, Identifiable {
    case meal
    case workout

    var id: Self {
        self
    }
}
