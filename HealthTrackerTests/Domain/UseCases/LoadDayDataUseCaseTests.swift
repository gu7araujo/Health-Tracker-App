//
//  LoadDayDataUseCaseTests.swift
//  HealthTrackerTests
//
//  Tests for LoadDayDataUseCase covering all loading scenarios with mocked repository.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct LoadDayDataUseCaseTests {
    // MARK: - Load All Days Tests

    @Test func execute_loadAllDays_returnsDataFromRepository() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [day1, day2]

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute()

        #expect(mockRepository.loadAllDaysCalled)
        #expect(result == [day1, day2])
    }

    @Test func execute_loadAllDays_returnsEmptyArray_whenNoData() {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        mockRepository.loadAllDaysResult = []

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute()

        #expect(mockRepository.loadAllDaysCalled)
        #expect(result.isEmpty)
    }

    @Test func execute_loadAllDays_returnsSingleDay() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())
        mockRepository.loadAllDaysResult = [day]

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute()

        #expect(mockRepository.loadAllDaysCalled)
        #expect(result == [day])
    }

    // MARK: - Load Day For Date Tests

    @Test func execute_forDate_returnsExistingDay() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let date = TestDataBuilder.fixedDate
        let recordedDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: date))
        mockRepository.dayDataForDateResult = [date: recordedDay]

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute(for: date)

        #expect(mockRepository.dayDataForDateCalledWith == date)
        #expect(result == recordedDay.dayData)
    }

    @Test func execute_forDate_returnsEmptyDay_whenNoDataExists() {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let date = TestDataBuilder.fixedDate
        mockRepository.dayDataForDateResult = [:] // No data

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute(for: date)

        #expect(mockRepository.dayDataForDateCalledWith == date)
        #expect(result == DayData(date: date))
    }

    @Test func execute_forDate_returnsEmptyDay_forDifferentDate() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let storedDate = TestDataBuilder.fixedDate
        let requestedDate = TestDataBuilder.fixedDatePlusOne
        let recordedDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: storedDate))
        mockRepository.dayDataForDateResult = [storedDate: recordedDay]

        let useCase = LoadDayDataUseCase(repository: mockRepository, logger: mockLogger)
        let result = useCase.execute(for: requestedDate)

        #expect(mockRepository.dayDataForDateCalledWith == requestedDate)
        #expect(result == DayData(date: requestedDate))
    }
}
