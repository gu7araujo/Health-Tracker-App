//
//  UpdateDayDataUseCaseTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct UpdateDayDataUseCaseTests {
    private func createUseCase() -> (useCase: UpdateDayDataUseCase, mockRepository: MockHealthDataRepository) {
        let mockRepository = MockHealthDataRepository()
        let useCase = UpdateDayDataUseCase(repository: mockRepository, logger: MockLogger())
        return (useCase, mockRepository)
    }

    @Test func execute_noStoredDay_createsAndSavesDay() throws {
        let (useCase, mockRepository) = createUseCase()

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = .good }

        let saved = try #require(mockRepository.savedDay)
        #expect(saved.dayData == DayData(date: TestDataBuilder.fixedDate, mood: .good))
    }

    @Test func execute_existingDay_appliesChangeAndKeepsOtherFields() throws {
        let (useCase, mockRepository) = createUseCase()
        let meal = Meal(description: "Lunch")
        let stored = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, meals: [meal], water: 1.0)))
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = stored

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = .sad }

        let saved = try #require(mockRepository.savedDay)
        #expect(saved.dayData == DayData(date: TestDataBuilder.fixedDate, meals: [meal], water: 1.0, mood: .sad))
    }

    @Test func execute_existingDay_replacesItInPlaceAndKeepsOtherDays() throws {
        let (useCase, mockRepository) = createUseCase()
        let stored = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, water: 1.0)))
        let other = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [stored, other]

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = .good }

        let changed = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, water: 1.0, mood: .good)))
        #expect(mockRepository.saveCalledWithDays == [changed, other])
    }

    @Test func execute_laterTimeOnStoredDay_replacesThatDay() throws {
        let (useCase, mockRepository) = createUseCase()
        let startOfDay = Calendar.current.startOfDay(for: TestDataBuilder.fixedDate)
        let morning = try #require(Calendar.current.date(byAdding: .hour, value: 8, to: startOfDay))
        let evening = try #require(Calendar.current.date(byAdding: .hour, value: 20, to: startOfDay))
        let stored = try #require(RecordedDayData(DayData(date: morning, water: 1.0)))
        mockRepository.loadAllDaysResult = [stored]

        useCase.execute(for: evening) { $0.mood = .good }

        let changed = try #require(RecordedDayData(DayData(date: morning, water: 1.0, mood: .good)))
        #expect(mockRepository.saveCalledWithDays == [changed])
    }

    @Test func execute_returnsDayBeforeAndAfterChange() throws {
        let (useCase, mockRepository) = createUseCase()
        let stored = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, water: 1.0)))
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = stored

        let change = useCase.execute(for: TestDataBuilder.fixedDate) { $0.water = 1.25 }

        #expect(change.before == DayData(date: TestDataBuilder.fixedDate, water: 1.0))
        #expect(change.after == DayData(date: TestDataBuilder.fixedDate, water: 1.25))
    }

    @Test func execute_changeLeavesDayEmpty_dropsItAndKeepsOtherDays() throws {
        let (useCase, mockRepository) = createUseCase()
        let emptied = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, mood: .good)))
        let other = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [emptied, other]

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = nil }

        #expect(mockRepository.saveCalledWithDays == [other])
    }

    @Test func execute_changeLeavesDayUnchanged_savesNothing() throws {
        let (useCase, mockRepository) = createUseCase()
        let stored = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, water: 5.0)))
        mockRepository.dayDataForDateResult[TestDataBuilder.fixedDate] = stored

        let change = useCase.execute(for: TestDataBuilder.fixedDate) { $0.addWater(liters: 0.25) }

        #expect(change.after == stored.dayData)
        #expect(mockRepository.saveCalledWithDays == nil)
    }

    @Test func execute_firstReadFailsThenSucceeds_keepsTheStoredDay() throws {
        let meal = Meal(description: "Lunch")
        let stored = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, meals: [meal])))
        let dataSource = FirstReadFailsDataSource(stored: [stored])
        let repository = HealthDataRepository(dataSource: dataSource)
        let useCase = UpdateDayDataUseCase(repository: repository, logger: MockLogger())

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = .good }

        #expect(dataSource.stored == [stored])
    }

    @Test func execute_noStoredDayAndChangeLeavesItEmpty_savesNothing() {
        let (useCase, mockRepository) = createUseCase()

        useCase.execute(for: TestDataBuilder.fixedDate) { $0.mood = nil }

        #expect(mockRepository.saveCalledWithDays == nil)
    }
}

/// Data source whose first load can't read the file and whose later loads can. Like `ICloudDriveDataSource`,
/// it writes nothing after a load that couldn't read the file.
private final class FirstReadFailsDataSource: LocalDataSourceProtocol {
    private(set) var stored: [RecordedDayData]
    private var loadCount = 0
    private(set) var lastLoadCouldNotRead = false

    init(stored: [RecordedDayData]) {
        self.stored = stored
    }

    func load() -> [RecordedDayData] {
        loadCount += 1
        lastLoadCouldNotRead = loadCount == 1
        return lastLoadCouldNotRead ? [] : stored
    }

    func save(_ days: [RecordedDayData]) -> Bool {
        if !lastLoadCouldNotRead {
            stored = days
        }
        return !lastLoadCouldNotRead
    }
}
