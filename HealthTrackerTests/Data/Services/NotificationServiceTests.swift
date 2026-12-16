//
//  NotificationServiceTests.swift
//  HealthTrackerTests
//
//  Tests for NotificationService: the UNKit bridging (option/status mapping),
//  scheduling, cancellation, and error propagation, driven
//  through the injected UserNotificationCentering fake.
//

import Foundation
@testable import HealthTracker
import Testing
import UserNotifications

@MainActor
struct NotificationServiceTests {
    private enum TestError: Error {
        case boom
    }

    private func makeService(center: MockUserNotificationCenter? = nil) -> NotificationService {
        NotificationService(notificationCenter: center ?? MockUserNotificationCenter(), logger: MockLogger())
    }

    private func tag(_ status: NotificationAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .authorized: "authorized"
        case .provisional: "provisional"
        case .ephemeral: "ephemeral"
        }
    }

    // MARK: - requestAuthorization

    @Test("Maps domain options to UN options and returns the granted result")
    func requestAuthorization_mapsOptionsAndReturnsGranted() async throws {
        let center = MockUserNotificationCenter()
        center.requestAuthorizationResult = true
        let service = makeService(center: center)

        let granted = try await service.requestAuthorization(options: [.alert, .sound, .badge])

        #expect(granted)
        #expect(center.requestAuthorizationOptions == [.alert, .sound, .badge])
    }

    @Test("Maps only the requested option subset")
    func requestAuthorization_mapsPartialOptions() async throws {
        let center = MockUserNotificationCenter()
        let service = makeService(center: center)

        _ = try await service.requestAuthorization(options: [.alert])

        #expect(center.requestAuthorizationOptions == [.alert])
    }

    @Test("Returns false when authorization is denied")
    func requestAuthorization_returnsFalseWhenDenied() async throws {
        let center = MockUserNotificationCenter()
        center.requestAuthorizationResult = false
        let service = makeService(center: center)

        let granted = try await service.requestAuthorization(options: [.alert])

        #expect(!granted)
    }

    @Test("Propagates errors thrown by the notification center")
    func requestAuthorization_propagatesError() async {
        let center = MockUserNotificationCenter()
        center.requestAuthorizationError = TestError.boom
        let service = makeService(center: center)

        await #expect(throws: TestError.self) {
            _ = try await service.requestAuthorization(options: [.alert])
        }
    }

    // MARK: - authorizationStatus

    @Test("Maps every UN authorization status to its domain counterpart", arguments: [
        (UNAuthorizationStatus.notDetermined, "notDetermined"),
        (.denied, "denied"),
        (.authorized, "authorized"),
        (.provisional, "provisional"),
        (.ephemeral, "ephemeral")
    ])
    func authorizationStatus_mapsUNStatusToDomain(unStatus: UNAuthorizationStatus, expected: String) async {
        let center = MockUserNotificationCenter()
        center.authorizationStatusResult = unStatus
        let service = makeService(center: center)

        let status = await service.authorizationStatus()

        #expect(tag(status) == expected)
    }

    @Test("Falls back to notDetermined for a status a future iOS adds")
    func authorizationStatus_mapsUnknownUNStatusToNotDetermined() async throws {
        let center = MockUserNotificationCenter()
        center.authorizationStatusResult = try #require(UNAuthorizationStatus(rawValue: 99))
        let service = makeService(center: center)

        let status = await service.authorizationStatus()

        #expect(tag(status) == "notDetermined")
    }

    // MARK: - scheduleNotification

    @Test("Builds a calendar-triggered request with the given content and timing")
    func scheduleNotification_buildsRequest() async throws {
        let center = MockUserNotificationCenter()
        let service = makeService(center: center)
        var components = DateComponents()
        components.hour = 13
        components.minute = 0

        try await service.scheduleNotification(
            identifier: "lunch-reminder",
            title: "Lunch",
            body: "Time to log lunch",
            dateComponents: components,
            repeats: true
        )

        #expect(center.addedRequests.count == 1)
        let request = try #require(center.addedRequests.first)
        #expect(request.identifier == "lunch-reminder")
        #expect(request.content.title == "Lunch")
        #expect(request.content.body == "Time to log lunch")
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.hour == 13)
        #expect(trigger.dateComponents.minute == 0)
    }

    @Test("Propagates errors thrown while adding a request")
    func scheduleNotification_propagatesError() async {
        let center = MockUserNotificationCenter()
        center.addError = TestError.boom
        let service = makeService(center: center)

        await #expect(throws: TestError.self) {
            try await service.scheduleNotification(
                identifier: "id",
                title: "T",
                body: "B",
                dateComponents: DateComponents(hour: 20),
                repeats: false
            )
        }
    }

    // MARK: - Cancellation

    @Test("cancelAllNotifications removes all pending requests")
    func cancelAllNotifications_delegatesToCenter() throws {
        let center = MockUserNotificationCenter()
        let service = makeService(center: center)

        service.cancelAllNotifications()
        try #require(center.removalFinished.wait(timeout: .now() + 1) == .success)

        #expect(center.removeAllPendingCalled)
    }

    @Test("cancelNotifications forwards the identifiers")
    func cancelNotifications_delegatesToCenter() throws {
        let center = MockUserNotificationCenter()
        let service = makeService(center: center)

        service.cancelNotifications(withIdentifiers: ["a", "b"])
        try #require(center.removalFinished.wait(timeout: .now() + 1) == .success)

        #expect(center.removedPendingIdentifiers == [["a", "b"]])
    }

    @Test("removeDeliveredNotifications forwards the identifiers")
    func removeDeliveredNotifications_delegatesToCenter() throws {
        let center = MockUserNotificationCenter()
        let service = makeService(center: center)

        service.removeDeliveredNotifications(withIdentifiers: ["x"])
        try #require(center.removalFinished.wait(timeout: .now() + 1) == .success)

        #expect(center.removedDeliveredIdentifiers == [["x"]])
    }

    enum Removal: CaseIterable {
        case allPending, pending, delivered
    }

    /// The center's removals are synchronous XPC that `usernotificationsd` can leave unanswered for
    /// minutes. A caller that waits holds its thread, and a few saves then fill Swift's cooperative pool.
    @Test("A removal returns before a stalled notification center answers", arguments: Removal.allCases)
    func removal_returnsBeforeStalledCenterAnswers(removal: Removal) throws {
        let center = MockUserNotificationCenter()
        let stall = DispatchSemaphore(value: 0)
        center.removalStall = stall
        let service = makeService(center: center)

        switch removal {
        case .allPending: service.cancelAllNotifications()
        case .pending: service.cancelNotifications(withIdentifiers: ["a"])
        case .delivered: service.removeDeliveredNotifications(withIdentifiers: ["a"])
        }
        stall.signal()
        try #require(center.removalFinished.wait(timeout: .now() + 1) == .success)

        #expect(center.removalStallTimedOut == false)
    }

    /// `ScheduleNotificationsUseCase` cancels all, then schedules: a removal still queued behind a
    /// stalled center must not reach it after the new request and remove it.
    @Test("A request scheduled after a cancel reaches the center after that cancel")
    func scheduleNotification_waitsForEarlierRemovals() async throws {
        let center = MockUserNotificationCenter()
        let stall = DispatchSemaphore(value: 0)
        center.removalStall = stall
        let service = makeService(center: center)

        service.cancelAllNotifications()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { stall.signal() }
        try await service.scheduleNotification(
            identifier: "id", title: "T", body: "B", dateComponents: DateComponents(hour: 20), repeats: false
        )

        #expect(center.callOrder == ["removeAllPending", "add"])
    }
}
