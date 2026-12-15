//
//  SaveDayDataUseCaseTests.swift
//  HealthTrackerTests
//
//  Tests for SaveDayDataUseCase covering batch save operations with mocked repository.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct SaveDayDataUseCaseTests {
    // MARK: - Batch Save Tests

    @Test func execute_saveDays_callsRepositoryWithCorrectData() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        let days = [day1, day2]

        let useCase = SaveDayDataUseCase(repository: mockRepository, logger: mockLogger)
        _ = useCase.execute(days: days)

        #expect(mockRepository.saveCalledWithDays != nil)
        #expect(mockRepository.saveCalledWithDays?.count == 2)
        #expect(mockRepository.saveCalledWithDays?[0] == day1)
        #expect(mockRepository.saveCalledWithDays?[1] == day2)
    }

    @Test(arguments: [true, false])
    func execute_saveDays_returnsWhetherTheRepositoryWrote(repositoryWrote: Bool) throws {
        let mockRepository = MockHealthDataRepository()
        mockRepository.saveResult = repositoryWrote
        let useCase = SaveDayDataUseCase(repository: mockRepository, logger: MockLogger())

        let wrote = try useCase.execute(days: [#require(TestDataBuilder.makeRecordedOptimalDay())])

        #expect(wrote == repositoryWrote)
    }

    @Test func execute_saveDays_withEmptyArray() {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()

        let useCase = SaveDayDataUseCase(repository: mockRepository, logger: mockLogger)
        _ = useCase.execute(days: [])

        #expect(mockRepository.saveCalledWithDays != nil)
        #expect(mockRepository.saveCalledWithDays?.isEmpty == true)
    }

    @Test func execute_saveDays_withSingleDay() throws {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let day = try #require(TestDataBuilder.makeRecordedOptimalDay())

        let useCase = SaveDayDataUseCase(repository: mockRepository, logger: mockLogger)
        _ = useCase.execute(days: [day])

        #expect(mockRepository.saveCalledWithDays != nil)
        #expect(mockRepository.saveCalledWithDays?.count == 1)
        #expect(mockRepository.saveCalledWithDays?[0] == day)
    }
}
