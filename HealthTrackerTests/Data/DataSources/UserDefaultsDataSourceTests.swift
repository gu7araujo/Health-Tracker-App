//
//  UserDefaultsDataSourceTests.swift
//  HealthTrackerTests
//
//  Tests for UserDefaultsDataSource, the read-only legacy store, with isolated UserDefaults.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
final class UserDefaultsDataSourceTests {
    // MARK: - Test Helpers

    /// The UserDefaults suite every test here uses (each test has its own storage key), cleared in `deinit`
    private let suite: TestUserDefaults
    private var testDefaults: UserDefaults {
        suite.defaults
    }

    /// A fresh storage key, so tests sharing the suite never read each other's data
    private let key = "test-key-\(UUID().uuidString)"

    init() throws {
        suite = try TestUserDefaults(name: "UserDefaultsDataSourceTests")
    }

    isolated deinit {
        suite.remove()
    }

    /// Writes `days` under `key` the way the pre-iCloud app stored them.
    private func store(_ days: [DayData]) throws {
        try testDefaults.set(JSONEncoder().encode(DayDataContainer(days: days)), forKey: key)
    }

    private func makeDataSource() -> UserDefaultsDataSource {
        UserDefaultsDataSource(userDefaults: testDefaults, storageKey: key)
    }

    @Test func deinit_removesTestSuite() throws {
        var tests: UserDefaultsDataSourceTests? = try UserDefaultsDataSourceTests()
        let suite = try #require(tests).suite
        suite.defaults.set(true, forKey: "probe")

        tests = nil

        #expect(suite.defaults.object(forKey: "probe") == nil)
    }

    // MARK: - Load Tests

    @Test func loadSkippingBadDays_returnsNothing_whenNoData() {
        let loaded = makeDataSource().loadSkippingBadDays()

        #expect(loaded.days.isEmpty)
        #expect(loaded.skippedDayCount == 0)
    }

    @Test func loadSkippingBadDays_returnsNothing_whenDataIsNotAContainer() {
        testDefaults.set(Data("corrupted data".utf8), forKey: key)

        let loaded = makeDataSource().loadSkippingBadDays()

        #expect(loaded.days.isEmpty)
        #expect(loaded.skippedDayCount == 0)
    }

    @Test func loadSkippingBadDays_keepsGoodDaysAndCountsTheBadOne() throws {
        let goodDay = TestDataBuilder.makeOptimalDay()
        let goodDayJSON = try #require(String(bytes: JSONEncoder().encode(goodDay), encoding: .utf8))
        testDefaults.set(Data("{\"days\": [\(goodDayJSON), {}]}".utf8), forKey: key)

        let loaded = makeDataSource().loadSkippingBadDays()

        #expect(loaded.days.map(\.dayData) == [goodDay])
        #expect(loaded.skippedDayCount == 1)
    }

    @Test func loadSkippingBadDays_returnsStoredDaysInOrder_whenEveryDayDecodes() throws {
        let day1 = TestDataBuilder.makeOptimalDay(date: TestDataBuilder.fixedDate)
        let day2 = TestDataBuilder.makeModerateDay(date: TestDataBuilder.fixedDatePlusOne)
        try store([day1, day2])

        let loaded = makeDataSource().loadSkippingBadDays()

        #expect(loaded.days.map(\.dayData) == [day1, day2])
        #expect(loaded.skippedDayCount == 0)
    }

    @Test func defaultStorageKey_isTheKeyTheMigrationClears() throws {
        let day = TestDataBuilder.makeOptimalDay()
        try testDefaults.set(JSONEncoder().encode(DayDataContainer(days: [day])), forKey: "store")
        let dataSource = UserDefaultsDataSource(userDefaults: testDefaults)
        #expect(dataSource.loadSkippingBadDays().days.map(\.dayData) == [day])

        testDefaults.clearLegacyStore()

        #expect(dataSource.loadSkippingBadDays().days.isEmpty)
    }

    @Test func loadSkippingBadDays_filtersOutEmptyDays() throws {
        let validDay = TestDataBuilder.makeOptimalDay()
        try store([TestDataBuilder.makeEmptyDay(), validDay])

        let loaded = makeDataSource().loadSkippingBadDays()

        #expect(loaded.days.map(\.dayData) == [validDay])
        #expect(loaded.skippedDayCount == 0)
    }
}
