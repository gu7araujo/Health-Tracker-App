//
//  MockUserNotificationCenter.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 08/03/26.
//

import Foundation
@testable import HealthTracker
import Synchronization
import UserNotifications

/// Mock implementation of `UserNotificationCentering` for testing `NotificationService`
/// without touching the real `UNUserNotificationCenter`. Follows the shared mock pattern:
/// `...Result`/`...Error` stubs for return values, and spies for interaction verification.
///
/// Tests read and set the `State` fields as properties of the mock (`center.addError = error`).
/// Every field sits behind one `Mutex`, because `NotificationService` calls the removals from its own
/// dispatch queue while the test thread reads the spies. Tests should only read or set a whole field:
/// a compound update locks twice (get, then set), so it belongs in a method here, inside one `withLock`.
@dynamicMemberLookup
final nonisolated class MockUserNotificationCenter: UserNotificationCentering {
    struct State {
        // MARK: - Stored Results

        var requestAuthorizationResult = true
        var requestAuthorizationError: Error?
        var authorizationStatusResult: UNAuthorizationStatus = .notDetermined
        var addError: Error?
        /// Makes every removal wait (up to 1 s) for a signal, like `usernotificationsd` stalling its reply.
        var removalStall: DispatchSemaphore?

        // MARK: - Call Tracking

        var requestAuthorizationOptions: UNAuthorizationOptions?
        var addedRequests: [AddedRequest] = []
        var removeAllPendingCalled = false
        var removedPendingIdentifiers: [[String]] = []
        var removedDeliveredIdentifiers: [[String]] = []
        /// Every add and removal, in the order the center received them.
        fileprivate(set) var callOrder: [String] = []
        /// True when a stalled removal was never released: its caller waited out the stall.
        fileprivate(set) var removalStallTimedOut = false
    }

    /// What a test checks of an added `UNNotificationRequest`, which isn't `Sendable` and so can't sit in `State`.
    struct AddedRequest {
        let identifier: String
        let title: String
        let body: String
        /// `nil` when the request's trigger is not a `UNCalendarNotificationTrigger`.
        let calendarTrigger: (dateComponents: DateComponents, repeats: Bool)?

        init(_ request: UNNotificationRequest) {
            identifier = request.identifier
            title = request.content.title
            body = request.content.body
            calendarTrigger = (request.trigger as? UNCalendarNotificationTrigger).map {
                ($0.dateComponents, $0.repeats)
            }
        }
    }

    private let state = Mutex(State())
    /// Signaled after each removal; wait on it before reading the removal spies.
    let removalFinished = DispatchSemaphore(value: 0)

    subscript<Value: Sendable>(dynamicMember keyPath: KeyPath<State, Value>) -> Value {
        state.withLock { $0[keyPath: keyPath] }
    }

    subscript<Value: Sendable>(dynamicMember keyPath: WritableKeyPath<State, Value>) -> Value {
        get { state.withLock { $0[keyPath: keyPath] } }
        set { state.withLock { $0[keyPath: keyPath] = newValue } }
    }

    // MARK: - UserNotificationCentering Implementation

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        let (error, result) = state.withLock {
            $0.requestAuthorizationOptions = options
            return ($0.requestAuthorizationError, $0.requestAuthorizationResult)
        }
        if let error {
            throw error
        }
        return result
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        state.withLock { $0.authorizationStatusResult }
    }

    func add(_ request: UNNotificationRequest) async throws {
        let request = AddedRequest(request)
        try state.withLock {
            if let error = $0.addError {
                throw error
            }
            $0.addedRequests.append(request)
            $0.callOrder.append("add")
        }
    }

    func removeAllPendingNotificationRequests() {
        stallIfAsked()
        state.withLock {
            $0.removeAllPendingCalled = true
            $0.callOrder.append("removeAllPending")
        }
        removalFinished.signal()
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        stallIfAsked()
        state.withLock { $0.removedPendingIdentifiers.append(identifiers) }
        removalFinished.signal()
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        stallIfAsked()
        state.withLock { $0.removedDeliveredIdentifiers.append(identifiers) }
        removalFinished.signal()
    }

    /// Waits outside the lock, so a stalled removal never blocks a test reading the spies.
    private func stallIfAsked() {
        guard let stall = state.withLock({ $0.removalStall }) else { return }
        let timedOut = stall.wait(timeout: .now() + 1) == .timedOut
        state.withLock { $0.removalStallTimedOut = timedOut }
    }
}
