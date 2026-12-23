//
//  MainViewModelLoadTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct MainViewModelLoadTests {
    private func createViewModel(
        now: @escaping () -> Date = { TestDataBuilder.fixedDate }
    ) -> (viewModel: MainViewModel, mockRepository: MockHealthDataRepository) {
        let mockRepository = MockHealthDataRepository()
        let mockLogger = MockLogger()
        let mockNotificationService = MockNotificationService()
        let viewModel = MainViewModel(
            loadUseCase: LoadDayDataUseCase(repository: mockRepository, logger: mockLogger),
            saveUseCase: SaveDayDataUseCase(repository: mockRepository, logger: mockLogger),
            cancelNotificationsUseCase: CancelNotificationsUseCase(
                notificationService: mockNotificationService, logger: mockLogger
            ),
            logger: mockLogger,
            now: now
        )
        return (viewModel, mockRepository)
    }

    @Test func initialization_setsDefaultState() {
        let (viewModel, _) = createViewModel()
        #expect(viewModel.days.isEmpty)
    }

    @Test func loadData_loadsFromRepository() throws {
        let (viewModel, mockRepository) = createViewModel()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [day1, day2]
        viewModel.selectedDate = day1.dayData.date
        viewModel.loadData()
        #expect(viewModel.days.count == 2)
        #expect(Calendar.current.isDate(viewModel.days[0].date, inSameDayAs: day1.dayData.date))
        #expect(Calendar.current.isDate(viewModel.days[1].date, inSameDayAs: day2.dayData.date))
    }

    @Test func loadData_createsEmptyDayForSelectedDate() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.loadData()
        #expect(viewModel.days.count == 1)
        #expect(viewModel.days[0].meals.isEmpty)
    }

    /// Regression: an App Intent writes the store while the app holds a stale in-memory copy.
    /// Reloading must pick up that write (so the next save doesn't overwrite it) and keep the selected date.
    @Test func loadData_again_picksUpExternalWriteAndKeepsSelectedDate() throws {
        let (viewModel, mockRepository) = createViewModel(now: { TestDataBuilder.fixedDatePlusOne })
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.loadData()
        #expect(viewModel.currentDayData?.water == nil)

        let written = try #require(RecordedDayData(DayData(date: TestDataBuilder.fixedDate, water: 0.25)))
        mockRepository.loadAllDaysResult = [written]
        viewModel.loadData()

        #expect(viewModel.selectedDate == TestDataBuilder.fixedDate)
        #expect(viewModel.currentDayData?.water == 0.25)
        #expect(viewModel.days.count == 1)
    }

    /// Regression for #102: the app stayed alive past Sunday midnight and still showed last week.
    @Test func loadData_again_movesTodayAndTheStripToTheNewWeek() throws {
        let calendar = Calendar(identifier: .gregorian)
        let sunday = try #require(calendar.date(from: DateComponents(year: 2024, month: 2, day: 18, hour: 23)))
        let monday = try #require(calendar.date(from: DateComponents(year: 2024, month: 2, day: 19)))
        var now = sunday
        let (viewModel, _) = createViewModel(now: { now })
        viewModel.loadData()
        #expect(CalendarStrip.startOfWeek(containing: viewModel.today) != monday)

        now = monday.addingTimeInterval(3600)
        viewModel.loadData()

        #expect(viewModel.today == monday)
        #expect(CalendarStrip.startOfWeek(containing: viewModel.today) == monday)
    }

    /// Sunday 18 turns into Monday 19: only a selection on today follows (#102).
    @Test(arguments: [(selected: 18, expected: 19), (selected: 17, expected: 17)])
    func loadData_onANewDay_movesOnlyASelectionOnToday(selected: Int, expected: Int) throws {
        var now = try noon(18)
        let (viewModel, mockRepository) = createViewModel(now: { now })
        viewModel.selectedDate = try noon(selected)
        viewModel.loadData()

        now = try noon(19)
        viewModel.loadData()
        viewModel.updateWater(1)

        #expect(try mockRepository.savedDay?.dayData.date == noon(expected))
    }

    /// An open entry is saved on the day it was opened for, and the next one lands on the new day (#102).
    @Test func loadData_onANewDay_waitsForTheOpenEntryToClose() throws {
        var now = try noon(18)
        let (viewModel, mockRepository) = createViewModel(now: { now })
        viewModel.loadData()

        now = try noon(19)
        viewModel.loadData(isEditing: true)
        viewModel.updateWater(1)
        #expect(try mockRepository.savedDay?.dayData.date == noon(18))

        viewModel.loadData()
        viewModel.updateWater(1)
        #expect(try mockRepository.savedDay?.dayData.date == noon(19))
    }

    /// The app was open at midnight. A record dated 00:00 would fall on the day before in a time zone further west.
    @Test func loadData_afterMidnight_datesTheDayWithTheCurrentTime() throws {
        var now = try noon(18)
        let (viewModel, mockRepository) = createViewModel(now: { now })
        viewModel.loadData()

        now = try Calendar.current.startOfDay(for: noon(19))
        viewModel.loadData()
        now = try noon(19)
        viewModel.loadData()
        viewModel.updateWater(1)

        #expect(try mockRepository.savedDay?.dayData.date == noon(19))
    }

    /// After a flight east, a selection made on today can read as the day after the stored `today`.
    @Test func loadData_selectionReadsAsTheDayAfterToday_followsToday() throws {
        let now = try noon(18)
        let (viewModel, mockRepository) = createViewModel(now: { now })
        viewModel.selectedDate = try noon(19)

        viewModel.loadData()
        viewModel.updateWater(1)

        #expect(mockRepository.savedDay?.dayData.date == now)
    }

    private func noon(_ day: Int) throws -> Date {
        let components = DateComponents(year: 2024, month: 2, day: day, hour: 12)
        return try #require(Calendar(identifier: .gregorian).date(from: components))
    }
}
