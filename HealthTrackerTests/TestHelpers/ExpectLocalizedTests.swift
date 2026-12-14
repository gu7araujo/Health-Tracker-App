//
//  ExpectLocalizedTests.swift
//  HealthTrackerTests
//

import Foundation
import Testing

@MainActor
struct ExpectLocalizedTests {
    @Test func expectLocalized_returnsTheTextForAKeyThatResolves() {
        #expect(expectLocalized("app_title") == NSLocalizedString("app_title", comment: ""))
    }

    @Test func expectLocalized_failsTheTest_whenTheKeyIsMissing() {
        withKnownIssue {
            _ = expectLocalized("no_such_localization_key")
        } matching: { issue in
            issue.comments.contains { $0.rawValue == "missing localization for no_such_localization_key" }
        }
    }
}
