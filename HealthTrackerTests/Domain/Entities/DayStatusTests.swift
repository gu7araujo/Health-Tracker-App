//
//  DayStatusTests.swift
//  HealthTrackerTests
//
//  Tests for DayStatus enum covering color mappings for each status.
//

import Foundation
@testable import HealthTracker
import SwiftUI
import Testing

@MainActor
struct DayStatusTests {
    // MARK: - Color Mapping Tests

    @Test(arguments: [
        (DayStatus.optimal, Color?.some(.green)),
        (.moderate, .some(.yellow)),
        (.poor, .some(.red)),
        (.incomplete, .some(.primary)),
        (.noData, nil)
    ])
    func color_mappings(status: DayStatus, expectedColor: Color?) {
        #expect(status.color == expectedColor)
    }

    // MARK: - Integration Tests with DayData

    /// The `TestDataBuilder` day for each status tier.
    enum TierDay {
        case optimal, moderate, poor, incomplete, empty

        @MainActor
        var dayData: DayData {
            switch self {
            case .optimal: TestDataBuilder.makeOptimalDay()
            case .moderate: TestDataBuilder.makeModerateDay()
            case .poor: TestDataBuilder.makePoorDay()
            case .incomplete: TestDataBuilder.makeIncompleteDay()
            case .empty: TestDataBuilder.makeEmptyDay()
            }
        }
    }

    @Test(arguments: [
        (TierDay.optimal, Color?.some(.green)),
        (.moderate, .some(.yellow)),
        (.poor, .some(.red)),
        (.incomplete, .some(.primary)),
        (.empty, nil)
    ])
    func dayData_statusColor_matchesItsTier(day: TierDay, expectedColor: Color?) {
        #expect(day.dayData.status.color == expectedColor)
    }
}
