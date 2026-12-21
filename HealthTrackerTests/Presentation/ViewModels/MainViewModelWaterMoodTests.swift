//
//  MainViewModelWaterMoodTests.swift
//  HealthTrackerTests
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct MainViewModelWaterMoodTests {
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
            logger: mockLogger
        )
        return (viewModel, mockRepository)
    }

    @Test func updateWater_updatesCurrentDay() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(1.5)
        #expect(viewModel.currentDayData?.water == 1.5)
        #expect(mockRepository.saveCalledWithDays != nil)
    }

    @Test func updateWater_zeroRemovesWater() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(2.0)
        viewModel.updateWater(0)
        #expect(viewModel.currentDayData?.water == nil)
    }

    /// A slider at 1.8 L can emit 1.7999999999999998; the day must still rate at 1.8 L.
    @Test func updateWater_atOptimalThresholdFromSlider_ratesDayOptimal() throws {
        let (viewModel, mockRepository) = createViewModel()
        var day = TestDataBuilder.makeOptimalDay()
        day.water = nil
        mockRepository.loadAllDaysResult = try [#require(RecordedDayData(day))]
        viewModel.selectedDate = day.date
        viewModel.loadData()
        viewModel.updateWater(1.7999999999999998)
        #expect(viewModel.currentDayStatus == .optimal)
    }

    @Test func updateWater_fromSlider_persistsRoundedWater() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(1.7999999999999998)
        #expect(mockRepository.saveCalledWithDays?.first?.dayData.water == 1.8)
    }

    /// The slider emits values that store the same total (a repeat, or one that rounds to it).
    @Test(arguments: [1.8, 1.7999999999999998])
    func updateWater_unchangedTotal_skipsSave(repeatValue: Double) throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(1.8)
        try #require(mockRepository.saveCalledWithDays?.first?.dayData.water == 1.8)
        mockRepository.saveCalledWithDays = nil
        viewModel.updateWater(repeatValue)
        #expect(mockRepository.saveCalledWithDays == nil)
    }

    @Test func updateWater_zeroOnDayWithoutWater_skipsSave() throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        let day = try #require(viewModel.currentDayData)
        try #require(day.water == nil)
        viewModel.updateWater(0)
        #expect(mockRepository.saveCalledWithDays == nil)
    }

    @Test func waterIntake_getter_returnsCurrentWater() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateWater(2.5)
        #expect(viewModel.waterIntake == 2.5)
    }

    @Test func waterIntake_getter_returnsZero_whenNil() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        #expect(viewModel.waterIntake == 0)
    }

    @Test func updateMood_updatesCurrentDay() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateMood(.good)
        #expect(viewModel.currentDayData?.mood == .good)
        #expect(mockRepository.saveCalledWithDays != nil)
    }

    @Test func updateMood_changesMood() {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateMood(.good)
        viewModel.updateMood(.sad)
        #expect(viewModel.currentDayData?.mood == .sad)
    }

    @Test func updateMood_sameMood_skipsSave() throws {
        let (viewModel, mockRepository) = createViewModel()
        mockRepository.loadAllDaysResult = []
        viewModel.loadData()
        viewModel.selectedDate = TestDataBuilder.fixedDate
        viewModel.updateMood(.good)
        try #require(mockRepository.saveCalledWithDays?.first?.dayData.mood == .good)
        mockRepository.saveCalledWithDays = nil
        viewModel.updateMood(.good)
        #expect(mockRepository.saveCalledWithDays == nil)
    }
}
