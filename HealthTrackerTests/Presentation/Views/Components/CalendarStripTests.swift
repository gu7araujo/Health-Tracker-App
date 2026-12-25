//
//  CalendarStripTests.swift
//  HealthTrackerTests
//

@testable import HealthTracker
import SwiftUI
import Testing
import UIKit

@MainActor
struct CalendarStripTests {
    /// The narrowest width an iPhone lays the strip out in: a 375 pt screen with Display Zoom.
    private let screenWidth: CGFloat = 320

    /// Regression for #105: a fixed 65 pt strip clipped its days at accessibility text sizes.
    @Test(arguments: [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility3, .accessibility5], [9, 28])
    func height_fitsADay(at textSize: DynamicTypeSize, dayNumber: Int) {
        let strip = makeStrip()

        let stripHeight = height(of: strip, width: screenWidth, at: textSize)

        #expect(stripHeight >= dayHeight(dayNumber, at: textSize))
    }

    /// The letter's circle was a fixed 30 pt, so only the number grew.
    @Test func dayHeight_doublesAtTheLargestTextSize() {
        #expect(dayHeight(9, at: .accessibility5) >= 2 * dayHeight(9, at: .large))
    }

    /// The strip centres its days, so days of different heights put their circles out of line.
    @Test func dayHeight_isTheSameWhenTheNumberShrinksToFit() {
        #expect(dayHeight(28, at: .accessibility5) == dayHeight(9, at: .accessibility5))
    }

    @Test func height_staysThe65PointsAtTheDefaultTextSize() {
        #expect(height(of: makeStrip(), width: screenWidth, at: .large) == 65)
    }

    /// The strip's identity (#102): the same all week, and new on Monday.
    @Test(arguments: [(day: 18, monday: 12), (day: 19, monday: 19), (day: 25, monday: 19), (day: 26, monday: 26)])
    func startOfWeek_isTheMondayOnOrBeforeTheDay(day: Int, monday: Int) throws {
        let calendar = Calendar(identifier: .gregorian)
        let date = try #require(calendar.date(from: DateComponents(year: 2024, month: 2, day: day, hour: 23)))
        let expected = try #require(calendar.date(from: DateComponents(year: 2024, month: 2, day: monday)))

        #expect(CalendarStrip.startOfWeek(containing: date) == expected)
    }

    private func makeStrip() -> CalendarStrip {
        CalendarStrip(
            selectedDate: .constant(TestDataBuilder.fixedDate), today: TestDataBuilder.fixedDate, days: []
        )
    }

    private func dayHeight(_ dayNumber: Int, at textSize: DynamicTypeSize) -> CGFloat {
        let day = CalendarStripDay(
            weekdayLetter: "W", dayNumber: dayNumber, isSelected: true, isFuture: false, status: .optimal
        ) {}
        return height(of: day, width: screenWidth / 7, at: textSize)
    }

    private func height(of view: some View, width: CGFloat, at textSize: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: view.dynamicTypeSize(textSize))
            .sizeThatFits(in: CGSize(width: width, height: 1000))
            .height
    }
}
