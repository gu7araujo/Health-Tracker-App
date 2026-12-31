//
//  MainViewModelDateTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct MainViewModelDateTests {
    private func createViewModel() -> (viewModel: MainViewModel,
                                       mockRepository: MockHealthDataRepository)
    {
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
            now: { TestDataBuilder.fixedDate }
        )
        return (viewModel, mockRepository)
    }

    @Test func selectedDate_change_ensuresDayDataExists() throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDatePlusOne
        try #require(viewModel.days.count == 2)
        #expect(Calendar.current.isDate(viewModel.days[1].date, inSameDayAs: TestDataBuilder.fixedDatePlusOne))
    }

    @Test func selectedDate_change_doesNotDuplicateExistingDay() throws {
        let (viewModel, mockRepository) = createViewModel()
        let existingDay = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        mockRepository.loadAllDaysResult = [existingDay]
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        #expect(viewModel.days.count == 1)
    }

    @Test func currentDayData_returnsCorrectDay() throws {
        let (viewModel, mockRepository) = createViewModel()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [day1, day2]
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDatePlusOne
        #expect(viewModel.currentDayData == day2.dayData)
    }

    /// Stores an optimal, a moderate and a poor day on consecutive days, then selects one of them.
    /// Each tier's explanation opens with its own header, so a wrong day's explanation fails.
    @Test(arguments: [
        (0, DayStatus.optimal, "day_status_explanation.optimal"),
        (1, .moderate, "day_status_explanation.moderate"),
        (2, .poor, "day_status_explanation.poor")
    ])
    func selectedDate_showsTheSelectedDaysStatusAndExplanation(
        dayOffset: Int, status: DayStatus, headerKey: String
    ) throws {
        let (viewModel, mockRepository) = createViewModel()
        let dates = try (0 ..< 3).map {
            try #require(Calendar.current.date(byAdding: .day, value: $0, to: TestDataBuilder.fixedDate))
        }
        let days = [
            TestDataBuilder.makeOptimalDay(date: dates[0]),
            TestDataBuilder.makeModerateDay(date: dates[1]),
            TestDataBuilder.makePoorDay(date: dates[2])
        ]
        mockRepository.loadAllDaysResult = try days.map { try #require(RecordedDayData($0)) }
        viewModel.loadData()

        viewModel.selectedDate = dates[dayOffset]

        #expect(viewModel.currentDayStatus == status)
        let explanation = try #require(viewModel.currentDayExplanation)
        #expect(explanation.hasPrefix(expectLocalized(headerKey)))
    }

    @Test func selectedDate_dayWithNothingStored_showsNoDataAndNoExplanation() throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = try [#require(TestDataBuilder.makeRecordedOptimalDay())]
        viewModel.loadData()

        viewModel.selectedDate = TestDataBuilder.fixedDatePlusOne

        let shown = try #require(viewModel.currentDayData)
        #expect(Calendar.current.isDate(shown.date, inSameDayAs: TestDataBuilder.fixedDatePlusOne))
        #expect(RecordedDayData(shown) == nil, "the selected day should be empty")
        #expect(viewModel.currentDayStatus == .noData)
        #expect(viewModel.currentDayExplanation == nil)
    }

    @Test func dateSwitch_preservesData() throws {
        let (viewModel, mockRepository) = createViewModel()
        let day1 = try #require(TestDataBuilder.makeRecordedOptimalDay(date: TestDataBuilder.fixedDate))
        let day2 = try #require(TestDataBuilder.makeRecordedModerateDay(date: TestDataBuilder.fixedDatePlusOne))
        mockRepository.loadAllDaysResult = [day1, day2]
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let firstDate = viewModel.currentDayData?.date
        viewModel.selectedDate = TestDataBuilder.fixedDatePlusOne
        let secondDate = viewModel.currentDayData?.date
        viewModel.selectedDate = TestDataBuilder.fixedDate
        #expect(firstDate == day1.dayData.date)
        #expect(secondDate == day2.dayData.date)
        #expect(viewModel.currentDayData?.date == day1.dayData.date)
    }
}
