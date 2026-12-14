//
//  ExpectLocalized.swift
//  HealthTrackerTests
//

import Foundation
import Testing

/// The app's text for `key`, failing the test when `Localizable.strings` lacks it. A missing key makes the
/// lookup and production's `String(localized:)` both return the bare key, so an unguarded test passes.
/// Build a format key's expected text with `String(format: expectLocalized("key %@"), argument)`.
func expectLocalized(_ key: String, sourceLocation: SourceLocation = #_sourceLocation) -> String {
    let text = NSLocalizedString(key, comment: "")
    #expect(text != key, "missing localization for \(key)", sourceLocation: sourceLocation)
    return text
}
