//
//  MockNotificationService.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 02/28/26.
//

import Foundation
@testable import HealthTracker
import Synchronization

/// Mock implementation of NotificationServiceProtocol for unit testing.
///
/// This mock allows tests to simulate various notification scenarios without
/// interacting with the real iOS notification system. It follows the same pattern
/// as MockHealthDataRepository, with configurable results and call tracking.
///
/// Tests can configure the mock to simulate:
/// - Permission granted (requestAuthorizationResult = true)
/// - Permission denied (requestAuthorizationResult = false)
/// - Authorization errors (set requestAuthorizationError)
/// - Different authorization statuses (notDetermined, authorized, denied, etc.)
///
/// Tests read and set the `State` fields as properties of the mock (`service.authorizationStatusResult = .authorized`).
/// Every field sits behind one `Mutex`, because the notification use cases call the mock from parallel off-main calls.
/// Tests should only read or set a whole field: `service.pendingIdentifiers.insert(x)` would lock twice (get, then
/// set), so a compound update belongs in a method here, inside one `withLock`.
@dynamicMemberLookup
final nonisolated class MockNotificationService: NotificationServiceProtocol {
    struct State {
        // MARK: - Stored Results

        /// The authorization status to return from authorizationStatus()
        var authorizationStatusResult: NotificationAuthorizationStatus = .notDetermined

        /// The result to return from requestAuthorization(options:)
        var requestAuthorizationResult: Bool = true

        /// Optional error to throw from requestAuthorization(options:)
        var requestAuthorizationError: Error?

        // MARK: - Call Tracking

        /// Tracks whether requestAuthorization was called
        var requestAuthorizationCalled = false

        /// Stores the options passed to requestAuthorization
        var requestAuthorizationOptionsUsed: NotificationAuthorizationOptions?

        // MARK: - Scheduling Methods

        /// Tracking properties for scheduling methods
        var scheduleNotificationCalled = false
        var scheduleNotificationIdentifiers: [String] = []
        var scheduleNotificationTitles: [String] = []
        var scheduleNotificationBodies: [String] = []
        var scheduleNotificationRepeats: [Bool] = []
        var scheduleNotificationDateComponents: [DateComponents] = []

        /// What would be pending in the system: scheduling adds, cancelling removes.
        var pendingIdentifiers: Set<String> = []

        /// Optional error to throw from scheduleNotification (after recording the call)
        var scheduleNotificationError: Error?

        var cancelAllNotificationsCalled = false
        var cancelAllNotificationsRanOnMainThread: Bool?

        // Tracking properties for cancellation methods
        var cancelNotificationsCalled = false
        var cancelNotificationsIdentifiers: [[String]] = []
        var cancelNotificationsRanOnMainThread: Bool?

        var removeDeliveredNotificationsCalled = false
        var removeDeliveredNotificationsIdentifiers: [[String]] = []

        /// Called from inside `cancelNotifications`, on whatever thread the caller used.
        var onCancelNotifications: (@Sendable () -> Void)?

        /// Awaited inside `scheduleNotification`, before the request is recorded.
        var onScheduleNotification: (@Sendable () async -> Void)?
    }

    private let state = Mutex(State())

    subscript<Value: Sendable>(dynamicMember keyPath: WritableKeyPath<State, Value>) -> Value {
        get { state.withLock { $0[keyPath: keyPath] } }
        set { state.withLock { $0[keyPath: keyPath] = newValue } }
    }

    // MARK: - NotificationServiceProtocol Implementation

    func requestAuthorization(options: NotificationAuthorizationOptions) async throws -> Bool {
        let (error, result) = state.withLock {
            $0.requestAuthorizationCalled = true
            $0.requestAuthorizationOptionsUsed = options
            return ($0.requestAuthorizationError, $0.requestAuthorizationResult)
        }

        if let error {
            throw error
        }

        return result
    }

    func authorizationStatus() async -> NotificationAuthorizationStatus {
        state.withLock { $0.authorizationStatusResult }
    }

    func scheduleNotification(
        identifier: String,
        title: String,
        body: String,
        dateComponents: DateComponents,
        repeats: Bool
    ) async throws {
        let onSchedule = state.withLock { $0.onScheduleNotification }
        await onSchedule?()
        let error = state.withLock {
            $0.scheduleNotificationCalled = true
            $0.scheduleNotificationIdentifiers.append(identifier)
            $0.scheduleNotificationTitles.append(title)
            $0.scheduleNotificationBodies.append(body)
            $0.scheduleNotificationRepeats.append(repeats)
            $0.scheduleNotificationDateComponents.append(dateComponents)
            $0.pendingIdentifiers.insert(identifier)
            return $0.scheduleNotificationError
        }

        if let error {
            throw error
        }
    }

    func cancelAllNotifications() {
        state.withLock {
            $0.cancelAllNotificationsCalled = true
            $0.cancelAllNotificationsRanOnMainThread = Thread.isMainThread
            $0.pendingIdentifiers.removeAll()
        }
    }

    func cancelNotifications(withIdentifiers identifiers: [String]) {
        let onCancel = state.withLock {
            $0.cancelNotificationsCalled = true
            $0.cancelNotificationsIdentifiers.append(identifiers)
            $0.cancelNotificationsRanOnMainThread = Thread.isMainThread
            $0.pendingIdentifiers.subtract(identifiers)
            return $0.onCancelNotifications
        }
        onCancel?()
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        state.withLock {
            $0.removeDeliveredNotificationsCalled = true
            $0.removeDeliveredNotificationsIdentifiers.append(identifiers)
        }
    }
}
