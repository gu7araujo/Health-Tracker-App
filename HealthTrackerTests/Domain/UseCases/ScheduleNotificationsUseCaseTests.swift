//
//  ScheduleNotificationsUseCaseTests.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 02/28/26.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct ScheduleNotificationsUseCaseTests {
    /// A Gregorian calendar pinned to `timeZone`, so the tests hold on any machine.
    private static func calendar(in timeZone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZone))
        return calendar
    }

    // MARK: - Authorization and Scheduling Tests

    @Test func execute_schedulesBothNotificationsWhenAuthorized() async throws {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: mockLogger)
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        // Verify scheduling was called
        #expect(mockService.scheduleNotificationCalled == true)

        // Verify 60 notifications scheduled (30 days × 2 notification types) (NOTIF-05, NOTIF-06)
        #expect(mockService.scheduleNotificationIdentifiers.count == 60)

        // Verify repeats disabled for per-day cancellation (NOTIF-10)
        #expect(mockService.scheduleNotificationRepeats.allSatisfy { $0 == false })
    }

    @Test func execute_cancelsExistingNotificationsBeforeScheduling() async throws {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: mockLogger)
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        // Verify cancellation called to prevent duplicates
        #expect(mockService.cancelAllNotificationsCalled == true)
    }

    /// Called from the main actor, the blocking clear-all system call still runs off the main thread.
    @Test func execute_cancelsAllOffMainThread() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: MockLogger())
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.cancelAllNotificationsRanOnMainThread == false)
    }

    /// Each status other than `.authorized` schedules nothing and leaves existing reminders alone (NOTIF-03).
    @Test(arguments: [
        NotificationAuthorizationStatus.notDetermined, .denied, .provisional, .ephemeral
    ])
    func execute_skipsSchedulingWhenNotAuthorized(status: NotificationAuthorizationStatus) async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = status

        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: MockLogger())
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.scheduleNotificationCalled == false)
        #expect(mockService.cancelAllNotificationsCalled == false)
    }

    // MARK: - Message Content Tests

    /// Each lunch reminder carries the lunch text and each evening reminder the evening text (NOTIF-07, NOTIF-08).
    @Test func execute_pairsEachReminderWithItsOwnBody() async throws {
        let lunchBody = NSLocalizedString("notification_lunch", comment: "")
        let eveningBody = NSLocalizedString("notification_evening", comment: "")
        try #require(lunchBody != "notification_lunch", "missing localization for notification_lunch")
        try #require(eveningBody != "notification_evening", "missing localization for notification_evening")
        try #require(lunchBody != eveningBody)
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: MockLogger())
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        let identifiers = mockService.scheduleNotificationIdentifiers
        let bodies = mockService.scheduleNotificationBodies
        try #require(identifiers.count == 60)
        try #require(bodies.count == 60)
        for (identifier, body) in zip(identifiers, bodies) {
            if identifier.hasPrefix("lunch-reminder-") {
                #expect(body == lunchBody, "\(identifier)")
            } else if identifier.hasPrefix("evening-reminder-") {
                #expect(body == eveningBody, "\(identifier)")
            } else {
                Issue.record("unexpected reminder identifier \(identifier)")
            }
        }
    }

    @Test func execute_usesAppNameAsTitle() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            appName: "Clune"
        )
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.scheduleNotificationTitles.count == 60)
        #expect(mockService.scheduleNotificationTitles.allSatisfy { $0 == "Clune" })
    }

    @Test func execute_fallsBackToAppTitleWhenAppNameIsMissing() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized

        let useCase = ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            appName: nil
        )
        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.scheduleNotificationTitles.count == 60)
        let title = expectLocalized("app_title")
        #expect(mockService.scheduleNotificationTitles.allSatisfy { $0 == title })
    }

    // MARK: - Date-Specific Scheduling Tests

    @Test func execute_startsTheWindowAtNow() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized
        let useCase = try ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            calendar: Self.calendar(in: "UTC")
        )

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        let identifiers = mockService.scheduleNotificationIdentifiers
        #expect(identifiers.first == "lunch-reminder-2024-02-20")
        #expect(identifiers.last == "evening-reminder-2024-03-20")
    }

    /// Noon UTC on Feb 20 is already 01:00 on Feb 21 in Auckland (UTC+13), so the window starts on Feb 21.
    @Test func execute_startsTheWindowOnTheCalendarsDay() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized
        let useCase = try ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            calendar: Self.calendar(in: "Pacific/Auckland")
        )

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        #expect(mockService.scheduleNotificationIdentifiers.first == "lunch-reminder-2024-02-21")
    }

    /// The times every build uses for days after today; `daysAfterNow` picks the window's first later day,
    /// the leap day, the first day of the next month and the window's last day.
    @Test(arguments: [
        (1, 2, 21), (9, 2, 29), (10, 3, 1), (29, 3, 20)
    ])
    func execute_schedulesLaterDaysAtOnePMAndEightPM(daysAfterNow: Int, month: Int, day: Int) async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized
        let useCase = try ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            calendar: Self.calendar(in: "UTC")
        )

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        let identifiers = mockService.scheduleNotificationIdentifiers
        let components = mockService.scheduleNotificationDateComponents
        try #require(identifiers.count == 60)
        try #require(components.count == 60)
        let lunch = daysAfterNow * 2
        let date = String(format: "2024-%02d-%02d", month, day)
        #expect(identifiers[lunch] == "lunch-reminder-\(date)")
        #expect(components[lunch] == DateComponents(year: 2024, month: month, day: day, hour: 13, minute: 0))
        #expect(identifiers[lunch + 1] == "evening-reminder-\(date)")
        #expect(components[lunch + 1] == DateComponents(year: 2024, month: month, day: day, hour: 20, minute: 0))
    }

    /// Debug builds (the test configuration) fire today's reminders 2 and 3 minutes after `now`.
    @Test func execute_schedulesTodayTwoAndThreeMinutesAfterNow() async throws {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = .authorized
        let useCase = try ScheduleNotificationsUseCase(
            notificationService: mockService,
            logger: MockLogger(),
            calendar: Self.calendar(in: "UTC")
        )

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        let components = mockService.scheduleNotificationDateComponents
        try #require(components.count == 60)
        #expect(components[0] == DateComponents(year: 2024, month: 2, day: 20, hour: 12, minute: 2))
        #expect(components[1] == DateComponents(year: 2024, month: 2, day: 20, hour: 12, minute: 3))
    }

    @Test func execute_usesDateSpecificIdentifiers() async throws {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        mockService.authorizationStatusResult = .authorized
        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: mockLogger)

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        // Split identifiers into lunch and evening groups
        let identifiers = mockService.scheduleNotificationIdentifiers
        let lunchIdentifiers = identifiers.filter { $0.contains("lunch-reminder-") }
        let eveningIdentifiers = identifiers.filter { $0.contains("evening-reminder-") }

        // Verify 30 lunch and 30 evening identifiers
        #expect(lunchIdentifiers.count == 30)
        #expect(eveningIdentifiers.count == 30)

        // Verify date portion has valid format (5 components: ["lunch", "reminder", "YYYY", "MM", "DD"])
        for identifier in identifiers {
            let components = identifier.split(separator: "-")
            #expect(components.count == 5) // e.g., "lunch-reminder-2026-03-01"

            // Verify year has 4 digits, month has 2 digits, day has 2 digits
            let year = String(components[2])
            let month = String(components[3])
            let day = String(components[4])
            #expect(year.count == 4)
            #expect(month.count == 2)
            #expect(day.count == 2)
        }
    }

    @Test func execute_schedulesNonRepeatingNotifications() async throws {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        mockService.authorizationStatusResult = .authorized
        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: mockLogger)

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        // Verify all 60 notifications have repeats: false
        #expect(mockService.scheduleNotificationRepeats.count == 60)
        #expect(mockService.scheduleNotificationRepeats.allSatisfy { $0 == false })
    }

    @Test func execute_schedulesFullDateComponents() async throws {
        let mockService = MockNotificationService()
        let mockLogger = MockLogger()
        mockService.authorizationStatusResult = .authorized
        let useCase = ScheduleNotificationsUseCase(notificationService: mockService, logger: mockLogger)

        try await useCase.execute(now: TestDataBuilder.fixedNoon)

        // Verify each DateComponent has year, month, day, hour, minute set
        #expect(mockService.scheduleNotificationDateComponents.count == 60)
        for component in mockService.scheduleNotificationDateComponents {
            #expect(component.year != nil)
            #expect(component.month != nil)
            #expect(component.day != nil)
            #expect(component.hour != nil)
            #expect(component.minute != nil)
        }
    }
}
