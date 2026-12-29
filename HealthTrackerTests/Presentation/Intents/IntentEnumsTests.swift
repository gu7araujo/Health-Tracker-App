//
//  IntentEnumsTests.swift
//  HealthTrackerTests
//

import AppIntents
import Foundation
@testable import HealthTracker
import Testing

/// Raw values are persisted by saved Shortcuts, so each one is pinned to a literal here.
/// A missing `caseDisplayRepresentations` entry is a runtime `fatalError` in App Intents, so coverage is checked too,
/// and each case's name in Shortcuts must read as the app's own word for it.
@MainActor
struct IntentEnumsTests {
    // MARK: - MoodAppEnum

    @Test(arguments: [
        (MoodAppEnum.good, "good", Mood.good),
        (.neutral, "neutral", .neutral),
        (.sad, "sad", .sad)
    ])
    func moodAppEnum_rawValueAndDomainMapping(appEnum: MoodAppEnum, rawValue: String, mood: Mood) {
        #expect(appEnum.rawValue == rawValue)
        #expect(appEnum.mood == mood)
    }

    @Test func moodAppEnum_coversEveryDomainCaseOnce() {
        #expect(MoodAppEnum.allCases.count == Mood.allCases.count)
        #expect(Set(MoodAppEnum.allCases.map(\.mood)) == Set(Mood.allCases))
    }

    @Test func moodAppEnum_everyCaseHasDisplayRepresentation() {
        #expect(Set(MoodAppEnum.caseDisplayRepresentations.keys) == Set(MoodAppEnum.allCases))
    }

    @Test(arguments: [
        (MoodAppEnum.good, "mood_good"),
        (.neutral, "mood_neutral"),
        (.sad, "mood_sad")
    ])
    func moodAppEnum_displayNameMatchesTheApps(appEnum: MoodAppEnum, key: String) throws {
        let title = try #require(MoodAppEnum.caseDisplayRepresentations[appEnum]).title
        #expect(title.key == key)
        #expect(expectLocalized(key) == appEnum.mood.localizedName)
    }

    // MARK: - MealSizeAppEnum

    @Test(arguments: [
        (MealSizeAppEnum.verySmall, "verySmall", Meal.Quantity.verySmall),
        (.small, "small", .small),
        (.medium, "medium", .medium),
        (.large, "large", .large)
    ])
    func mealSizeAppEnum_rawValueAndDomainMapping(
        appEnum: MealSizeAppEnum,
        rawValue: String,
        quantity: Meal.Quantity
    ) {
        #expect(appEnum.rawValue == rawValue)
        #expect(appEnum.quantity == quantity)
    }

    @Test func mealSizeAppEnum_coversEveryDomainCaseOnce() {
        #expect(MealSizeAppEnum.allCases.count == Meal.Quantity.allCases.count)
        #expect(Set(MealSizeAppEnum.allCases.map(\.quantity)) == Set(Meal.Quantity.allCases))
    }

    @Test func mealSizeAppEnum_everyCaseHasDisplayRepresentation() {
        #expect(Set(MealSizeAppEnum.caseDisplayRepresentations.keys) == Set(MealSizeAppEnum.allCases))
    }

    @Test(arguments: [
        (MealSizeAppEnum.verySmall, "meal_quantity_very_small"),
        (.small, "meal_quantity_small"),
        (.medium, "meal_quantity_medium"),
        (.large, "meal_quantity_large")
    ])
    func mealSizeAppEnum_displayNameMatchesTheApps(appEnum: MealSizeAppEnum, key: String) throws {
        let title = try #require(MealSizeAppEnum.caseDisplayRepresentations[appEnum]).title
        #expect(title.key == key)
        #expect(expectLocalized(key) == appEnum.quantity.localizedName)
    }

    // MARK: - MealSatisfactionAppEnum

    @Test(arguments: [
        (MealSatisfactionAppEnum.thirty, "thirty", Meal.Satisfaction.thirty),
        (.fifty, "fifty", .fifty),
        (.eighty, "eighty", .eighty),
        (.hundred, "hundred", .hundred)
    ])
    func mealSatisfactionAppEnum_rawValueAndDomainMapping(
        appEnum: MealSatisfactionAppEnum,
        rawValue: String,
        satisfaction: Meal.Satisfaction
    ) {
        #expect(appEnum.rawValue == rawValue)
        #expect(appEnum.satisfaction == satisfaction)
    }

    @Test func mealSatisfactionAppEnum_coversEveryDomainCaseOnce() {
        #expect(MealSatisfactionAppEnum.allCases.count == Meal.Satisfaction.allCases.count)
        #expect(Set(MealSatisfactionAppEnum.allCases.map(\.satisfaction)) == Set(Meal.Satisfaction.allCases))
    }

    @Test func mealSatisfactionAppEnum_everyCaseHasDisplayRepresentation() {
        #expect(
            Set(MealSatisfactionAppEnum.caseDisplayRepresentations.keys) == Set(MealSatisfactionAppEnum.allCases)
        )
    }

    @Test(arguments: [
        (MealSatisfactionAppEnum.thirty, "satisfaction_thirty"),
        (.fifty, "satisfaction_fifty"),
        (.eighty, "satisfaction_eighty"),
        (.hundred, "satisfaction_hundred")
    ])
    func mealSatisfactionAppEnum_displayNameMatchesTheApps(appEnum: MealSatisfactionAppEnum, key: String) throws {
        let title = try #require(MealSatisfactionAppEnum.caseDisplayRepresentations[appEnum]).title
        #expect(title.key == key)
        #expect(expectLocalized(key) == appEnum.satisfaction.localizedName)
    }

    // MARK: - WorkoutIntensityAppEnum

    @Test(arguments: [
        (WorkoutIntensityAppEnum.low, "low", Workout.Intensity.low),
        (.medium, "medium", .medium),
        (.high, "high", .high)
    ])
    func workoutIntensityAppEnum_rawValueAndDomainMapping(
        appEnum: WorkoutIntensityAppEnum,
        rawValue: String,
        intensity: Workout.Intensity
    ) {
        #expect(appEnum.rawValue == rawValue)
        #expect(appEnum.intensity == intensity)
    }

    @Test func workoutIntensityAppEnum_coversEveryDomainCaseOnce() {
        #expect(WorkoutIntensityAppEnum.allCases.count == Workout.Intensity.allCases.count)
        #expect(Set(WorkoutIntensityAppEnum.allCases.map(\.intensity)) == Set(Workout.Intensity.allCases))
    }

    @Test func workoutIntensityAppEnum_everyCaseHasDisplayRepresentation() {
        #expect(
            Set(WorkoutIntensityAppEnum.caseDisplayRepresentations.keys) == Set(WorkoutIntensityAppEnum.allCases)
        )
    }

    @Test(arguments: [
        (WorkoutIntensityAppEnum.low, "workout_intensity_low"),
        (.medium, "workout_intensity_medium"),
        (.high, "workout_intensity_high")
    ])
    func workoutIntensityAppEnum_displayNameMatchesTheApps(appEnum: WorkoutIntensityAppEnum, key: String) throws {
        let title = try #require(WorkoutIntensityAppEnum.caseDisplayRepresentations[appEnum]).title
        #expect(title.key == key)
        #expect(expectLocalized(key) == appEnum.intensity.localizedName)
    }

    // MARK: - Type names

    /// Shortcuts shows each type's name above its picker; a key missing from `Localizable.strings` shows raw.
    @Test(arguments: [
        (MoodAppEnum.typeDisplayRepresentation.name.key, "intent_type_mood"),
        (MealSizeAppEnum.typeDisplayRepresentation.name.key, "intent_type_meal_size"),
        (MealSatisfactionAppEnum.typeDisplayRepresentation.name.key, "intent_type_meal_satisfaction"),
        (WorkoutIntensityAppEnum.typeDisplayRepresentation.name.key, "intent_type_workout_intensity")
    ])
    func appEnums_typeNamesUseTheirOwnLocalizedKey(key: String, expectedKey: String) {
        #expect(key == expectedKey)
        #expect(!expectLocalized(key).isEmpty)
    }
}
