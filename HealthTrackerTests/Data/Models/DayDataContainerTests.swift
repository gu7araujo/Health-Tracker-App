//
//  DayDataContainerTests.swift
//  HealthTrackerTests
//
//  Tests for DayDataContainer model covering Codable conformance.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct DayDataContainerTests {
    // MARK: - Initialization Tests

    @Test func initialization_withEmptyArray() {
        let container = DayDataContainer(days: [])

        #expect(container.days.isEmpty)
    }

    @Test func initialization_withDays() {
        let day1 = TestDataBuilder.makeOptimalDay()
        let day2 = TestDataBuilder.makeModerateDay()
        let container = DayDataContainer(days: [day1, day2])

        #expect(container.days.count == 2)
        #expect(container.days[0] == day1)
        #expect(container.days[1] == day2)
    }

    // MARK: - Codable Tests

    @Test func codable_roundTrip_withEmptyArray() throws {
        let original = DayDataContainer(days: [])

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayDataContainer.self, from: encoded)

        #expect(decoded.days.isEmpty)
    }

    @Test func codable_roundTrip_withSingleDay() throws {
        let day = TestDataBuilder.makeOptimalDay()
        let original = DayDataContainer(days: [day])

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayDataContainer.self, from: encoded)

        #expect(decoded.days.count == 1)
        #expect(decoded.days[0] == day)
    }

    @Test func codable_roundTrip_withMultipleDays() throws {
        let day1 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDate)
        let day2 = TestDataBuilder.makeModerateDay(date: TestDataBuilder.fixedDatePlusOne)
        let day3 = TestDataBuilder.makePoorDay(date: TestDataBuilder.fixedDate)
        let original = DayDataContainer(days: [day1, day2, day3])

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayDataContainer.self, from: encoded)

        #expect(decoded.days.count == 3)
        #expect(decoded.days[0] == day1)
        #expect(decoded.days[1] == day2)
        #expect(decoded.days[2] == day3)
    }

    @Test func codable_preservesAllDayDataProperties() throws {
        let day = TestDataBuilder.makeOptimalDay()
        let original = DayDataContainer(days: [day])

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayDataContainer.self, from: encoded)

        let decodedDay = decoded.days[0]
        #expect(decodedDay.date == day.date)
        #expect(decodedDay.meals.count == day.meals.count)
        #expect(decodedDay.workouts.count == day.workouts.count)
        #expect(decodedDay.water == day.water)
        #expect(decodedDay.mood == day.mood)
    }

    // MARK: - decodeSkippingBadDays

    @Test func decodeSkippingBadDays_keepsGoodDaysAndCountsTheBadOnes() throws {
        let goodDay = TestDataBuilder.makeOptimalDay()
        let goodDayJSON = try #require(String(bytes: JSONEncoder().encode(goodDay), encoding: .utf8))
        let data = Data("{\"days\": [\(goodDayJSON), {}, null]}".utf8)

        let decoded = try DayDataContainer.decodeSkippingBadDays(from: data)

        #expect(decoded.days == [goodDay])
        #expect(decoded.skippedDayCount == 2)
    }

    @Test func decodeSkippingBadDays_emptyDays_returnsNothingSkipped() throws {
        let decoded = try DayDataContainer.decodeSkippingBadDays(from: Data("{\"days\": []}".utf8))

        #expect(decoded.days.isEmpty)
        #expect(decoded.skippedDayCount == 0)
    }

    @Test(arguments: ["{}", "[]", "not json"])
    func decodeSkippingBadDays_throwsWhenNotAContainer(json: String) {
        #expect(throws: DecodingError.self) {
            try DayDataContainer.decodeSkippingBadDays(from: Data(json.utf8))
        }
    }

    // MARK: - decodesLosslessly

    /// Days with nil and empty fields too, which this version must write back the same way it read them.
    /// An empty day also round-trips; `load()` drops it by design, as it holds no data.
    @Test func decodesLosslessly_trueForAFileThisVersionWrote() throws {
        let oneDay: TimeInterval = 86400
        let container = DayDataContainer(days: [
            TestDataBuilder.makeOptimalDay(),
            TestDataBuilder.makeModerateDay(date: TestDataBuilder.fixedDate.addingTimeInterval(oneDay)),
            TestDataBuilder.makePoorDay(date: TestDataBuilder.fixedDate.addingTimeInterval(2 * oneDay)),
            TestDataBuilder.makeIncompleteDay(date: TestDataBuilder.fixedDate.addingTimeInterval(3 * oneDay)),
            TestDataBuilder.makeEmptyDay(date: TestDataBuilder.fixedDate.addingTimeInterval(4 * oneDay))
        ])

        #expect(try DayDataContainer.decodesLosslessly(JSONEncoder().encode(container)))
    }

    @Test(arguments: LossyEdit.allCases)
    func decodesLosslessly_falseWhenASaveWouldChangeTheFile(edit: LossyEdit) throws {
        let container = DayDataContainer(days: [TestDataBuilder.makePoorDay()])
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(container)) as? [String: Any]
        )
        var days = try #require(json["days"] as? [[String: Any]])
        var meals = try #require(days[0]["meals"] as? [[String: Any]])
        var workouts = try #require(days[0]["workouts"] as? [[String: Any]])
        try #require(!meals.isEmpty && !workouts.isEmpty)
        try #require(DayDataContainer.decodesLosslessly(JSONSerialization.data(withJSONObject: json)))
        switch edit {
        case .newerVersionDayKey: days[0]["sleepHours"] = 7.5
        case .newerVersionFileKey: json["version"] = 2
        case .durationAboveRange: workouts[0]["duration"] = ["minutes": 500]
        case .durationBelowRange: workouts[0]["duration"] = ["minutes": 0]
        case .legacyDuration: workouts[0]["duration"] = 2
        case .legacyMealDescription:
            meals[0]["items"] = nil
            meals[0]["description"] = "Toast"
        case .legacyWorkoutWithoutIntensity: workouts[0]["intensity"] = nil
        }
        days[0]["meals"] = meals
        days[0]["workouts"] = workouts
        json["days"] = days
        let data = try JSONSerialization.data(withJSONObject: json)
        try #require(try DayDataContainer.decodeSkippingBadDays(from: data).skippedDayCount == 0)

        #expect(!DayDataContainer.decodesLosslessly(data))
    }

    @Test(arguments: ["{}", "[]", "not json", "{\"days\": [{}]}"])
    func decodesLosslessly_falseWhenSomethingDoesNotDecode(json: String) {
        #expect(!DayDataContainer.decodesLosslessly(Data(json.utf8)))
    }

    @Test func codable_handlesEmptyDays() throws {
        let emptyDay = TestDataBuilder.makeEmptyDay()
        let original = DayDataContainer(days: [emptyDay])

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(DayDataContainer.self, from: encoded)

        #expect(decoded.days.count == 1)
        #expect(decoded.days[0].meals.isEmpty)
        #expect(decoded.days[0].workouts.isEmpty)
        #expect(decoded.days[0].water == nil)
        #expect(decoded.days[0].mood == nil)
    }
}

/// Edits that leave every day decodable, but that a save would drop or rewrite.
enum LossyEdit: CaseIterable {
    /// A day key a newer app version wrote.
    case newerVersionDayKey
    /// A top-level key a newer app version wrote.
    case newerVersionFileKey
    /// A workout duration `Workout.Duration` clamps to 300.
    case durationAboveRange
    /// A workout duration `Workout.Duration` clamps to 1.
    case durationBelowRange
    /// The pre-`{"minutes": X}` integer duration the duration migration rewrites.
    case legacyDuration
    /// The single meal `description` the meal items migration rewrites as `items`.
    case legacyMealDescription
    /// A workout from before `intensity`, which the intensity migration adds.
    case legacyWorkoutWithoutIntensity
}
