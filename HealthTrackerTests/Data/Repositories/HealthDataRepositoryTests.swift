//
//  HealthDataRepositoryTests.swift
//  HealthTrackerTests
//
//  Tests for HealthDataRepository covering all repository operations with mocked data source.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct HealthDataRepositoryTests {
    // MARK: - Load All Days Tests

    @Test func loadAllDays_returnsDataFromDataSource() throws {
        let mockDataSource = MockLocalDataSource()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        mockDataSource.loadResult = [day1, day2]

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.loadAllDays()

        #expect(mockDataSource.loadCalled)
        #expect(result.count == 2)
        #expect(result[0] == day1)
        #expect(result[1] == day2)
    }

    @Test func loadAllDays_returnsEmptyArray_whenNoData() {
        let mockDataSource = MockLocalDataSource()
        mockDataSource.loadResult = []

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.loadAllDays()

        #expect(mockDataSource.loadCalled)
        #expect(result.isEmpty)
    }

    // MARK: - Save Days Tests

    @Test func save_callsDataSourceWithCorrectData() throws {
        let mockDataSource = MockLocalDataSource()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay())
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay())
        let days = [day1, day2]

        let repository = HealthDataRepository(dataSource: mockDataSource)
        _ = repository.save(days: days)

        #expect(mockDataSource.saveCalledWith != nil)
        #expect(mockDataSource.saveCalledWith?.count == 2)
        #expect(mockDataSource.saveCalledWith?[0] == day1)
        #expect(mockDataSource.saveCalledWith?[1] == day2)
    }

    @Test(arguments: [true, false])
    func save_returnsWhetherTheDataSourceWrote(dataSourceWrote: Bool) throws {
        let mockDataSource = MockLocalDataSource()
        mockDataSource.saveResult = dataSourceWrote
        let repository = HealthDataRepository(dataSource: mockDataSource)

        let wrote = try repository.save(days: [#require(TestDataBuilder.makeRecordedOptimalDay())])

        #expect(wrote == dataSourceWrote)
    }

    // MARK: - Day Data For Date Tests

    @Test func dayData_forDate_findsExistingDay() throws {
        let mockDataSource = MockLocalDataSource()
        let date = TestDataBuilder.fixedDate
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay(date: date))
        mockDataSource.loadResult = [day]

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.dayData(for: date)

        #expect(result == day)
    }

    @Test func dayData_forDate_returnsNil_whenNoMatch() {
        let mockDataSource = MockLocalDataSource()
        mockDataSource.loadResult = []

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.dayData(for: TestDataBuilder.fixedDate)

        #expect(result == nil)
    }

    @Test("Finds day data even with different times on same calendar day")
    func dayData_forDate_matchesSameCalendarDay() throws {
        let mockDataSource = MockLocalDataSource()
        // Create a date at noon in the current calendar
        let calendar = Calendar.current
        var components = calendar.dateComponents([.year, .month, .day], from: TestDataBuilder.fixedDate)
        components.hour = 12
        components.minute = 0
        let storedDate = try #require(calendar.date(from: components))

        // Create another date at 3 PM on the same day
        var queryComponents = components
        queryComponents.hour = 15
        let queryDate = try #require(calendar.date(from: queryComponents))

        let storedDay = TestDataBuilder.makeOptimalDay(date: storedDate)
        let recorded = try #require(RecordedDayData(storedDay))
        mockDataSource.loadResult = [recorded]

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.dayData(for: queryDate)

        // Should find the day because they're on the same calendar day
        #expect(result != nil)
    }

    @Test("Returns nil when querying different calendar day")
    func dayData_forDate_doesNotMatchDifferentDay() throws {
        let mockDataSource = MockLocalDataSource()
        let storedDate = TestDataBuilder.fixedDate
        let queryDate = TestDataBuilder.fixedDatePlusOne

        let day = try #require(TestDataBuilder.makeRecordedOptimalDay(date: storedDate))
        mockDataSource.loadResult = [day]

        let repository = HealthDataRepository(dataSource: mockDataSource)
        let result = repository.dayData(for: queryDate)

        #expect(result == nil)
    }
}
