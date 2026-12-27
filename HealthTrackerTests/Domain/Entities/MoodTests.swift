//
//  MoodTests.swift
//  HealthTrackerTests
//
//  Tests for Mood enum covering all cases, emoji mappings, color mappings,
//  localized names, and Codable conformance.
//

import Foundation
@testable import HealthTracker
import SwiftUI
import Testing

@MainActor
struct MoodTests {
    // MARK: - Enum Cases Tests

    /// The mood section shows a button per case of `allCases`, in this order.
    @Test func allCases_areOrdered() {
        #expect(Mood.allCases == [.good, .neutral, .sad])
    }

    // MARK: - Emoji Mapping Tests

    @Test(arguments: [
        (Mood.good, "😁"),
        (.neutral, "😐"),
        (.sad, "😔")
    ])
    func emoji_mappings(mood: Mood, expectedEmoji: String) {
        #expect(mood.emoji == expectedEmoji)
    }

    // MARK: - Localized Name Tests

    @Test(arguments: [
        (Mood.good, "mood_good"),
        (.neutral, "mood_neutral"),
        (.sad, "mood_sad")
    ])
    func localizedName_mappings(mood: Mood, localizationKey: String) {
        #expect(mood.localizedName == expectLocalized(localizationKey))
    }

    // MARK: - Color Mapping Tests

    @Test(arguments: [
        (Mood.good, Color.green),
        (.neutral, .orange),
        (.sad, .red)
    ])
    func color_mappings(mood: Mood, expectedColor: Color) {
        #expect(mood.color == expectedColor)
    }

    // MARK: - Raw Value Tests

    @Test func rawValue_mappings_areCorrect() {
        #expect(Mood.good.rawValue == "Good")
        #expect(Mood.neutral.rawValue == "Neutral")
        #expect(Mood.sad.rawValue == "Sad")
    }

    @Test func initialization_fromRawValue() {
        #expect(Mood(rawValue: "Good") == .good)
        #expect(Mood(rawValue: "Neutral") == .neutral)
        #expect(Mood(rawValue: "Sad") == .sad)
        #expect(Mood(rawValue: "Invalid") == nil)
    }

    // MARK: - Codable Tests

    @Test("Each mood encodes to, and decodes from, the JSON string saved days store", arguments: [
        (Mood.good, #""Good""#),
        (.neutral, #""Neutral""#),
        (.sad, #""Sad""#)
    ])
    func codable_matchesStoredJSON(mood: Mood, json: String) throws {
        let encoded = try JSONEncoder().encode(mood)
        #expect(String(bytes: encoded, encoding: .utf8) == json)
        #expect(try JSONDecoder().decode(Mood.self, from: Data(json.utf8)) == mood)
    }

    // MARK: - Equatable Tests

    @Test func equatable_sameValues_areEqual() {
        #expect(Mood.good == Mood.good)
        #expect(Mood.neutral == Mood.neutral)
        #expect(Mood.sad == Mood.sad)
    }

    @Test func equatable_differentValues_areNotEqual() {
        #expect(Mood.good != Mood.neutral)
        #expect(Mood.good != Mood.sad)
        #expect(Mood.neutral != Mood.sad)
    }
}
