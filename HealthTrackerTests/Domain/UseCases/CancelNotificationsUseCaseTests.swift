//
//  CancelNotificationsUseCaseTests.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 02/28/26.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct CancelNotificationsUseCaseTests {
    /// Called from the main actor, the blocking system call still runs off the main thread.
    @Test func execute_runsOffMainThread() async {
        let mockService = MockNotificationService()
        let useCase = CancelNotificationsUseCase(notificationService: mockService, logger: MockLogger())
        await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.cancelNotificationsRanOnMainThread == false)
    }

    /// Noon UTC on 2024-02-20 is already 2024-02-21 in Auckland (UTC+13) and still 2024-02-20 in Honolulu (UTC-10).
    @Test(arguments: [
        ("Pacific/Auckland", "2024-02-21"),
        ("Pacific/Honolulu", "2024-02-20")
    ])
    func execute_cancelsPendingAndDeliveredRemindersOfNowsDayInCalendar(timeZone: String, day: String) async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZone))
        let mockService = MockNotificationService()
        let useCase = CancelNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            calendar: calendar
        )
        await useCase.execute(now: TestDataBuilder.fixedNoon)

        let expectedIdentifiers = ["lunch-reminder-\(day)", "evening-reminder-\(day)"]

        // Pending (NOTIF-11) and delivered reminders are both cancelled, under that day's identifiers (NOTIF-13)
        #expect(mockService.cancelNotificationsIdentifiers == [expectedIdentifiers])
        #expect(mockService.removeDeliveredNotificationsIdentifiers == [expectedIdentifiers])
    }

    /// Every save fires its own `execute()`, and they now run in parallel off the main actor.
    @Test func execute_concurrentCalls_recordsEveryCall() async {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        let useCase = CancelNotificationsUseCase(notificationService: mockService, logger: mockLogger)

        await withTaskGroup { group in
            for _ in 0 ..< 1000 {
                group.addTask { await useCase.execute(now: TestDataBuilder.fixedNoon) }
            }
        }

        #expect(mockService.cancelNotificationsIdentifiers.count == 1000)
        #expect(mockService.removeDeliveredNotificationsIdentifiers.count == 1000)
        #expect(mockLogger.infoMessages.count == 1000)
    }
}
