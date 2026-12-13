//
//  RequestNotificationPermissionUseCaseTests.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 02/28/26.
//

import Foundation
@testable import HealthTracker
import Testing

@MainActor
struct RequestNotifPermissionUseCaseTests { // "Notif": type_name caps type names at 40 characters
    private enum TestError: Error {
        case boom
    }

    // MARK: - Execute (Permission Request) Tests

    @Test func execute_requestsAlertSoundAndBadge() async throws {
        let mockService = MockNotificationService()

        let useCase = RequestNotificationPermissionUseCase(notificationService: mockService, logger: MockLogger())
        _ = try await useCase.execute()

        #expect(mockService.requestAuthorizationOptionsUsed == [.alert, .sound, .badge])
    }

    @Test(arguments: [true, false])
    func execute_returnsTheServicesAnswer(granted: Bool) async throws {
        let mockService = MockNotificationService()
        mockService.requestAuthorizationResult = granted

        let useCase = RequestNotificationPermissionUseCase(notificationService: mockService, logger: MockLogger())

        #expect(try await useCase.execute() == granted)
    }

    /// `NotificationPermissionManager` logs a thrown error apart from a denial, so the use case must not
    /// turn one into `false`.
    @Test func execute_rethrowsTheServicesError() async {
        let mockService = MockNotificationService()
        mockService.requestAuthorizationError = TestError.boom

        let useCase = RequestNotificationPermissionUseCase(notificationService: mockService, logger: MockLogger())

        await #expect(throws: TestError.boom) {
            try await useCase.execute()
        }
    }

    // MARK: - Authorization Status Tests

    @Test(arguments: [
        (NotificationAuthorizationStatus.authorized, true),
        (.denied, false),
        (.notDetermined, false),
        (.provisional, false),
        (.ephemeral, false)
    ])
    func isAuthorized_isTrueOnlyWhenAuthorized(status: NotificationAuthorizationStatus, expected: Bool) async {
        let mockService = MockNotificationService()
        mockService.authorizationStatusResult = status

        let useCase = RequestNotificationPermissionUseCase(notificationService: mockService, logger: MockLogger())
        let authorized = await useCase.isAuthorized()

        #expect(mockService.authorizationStatusCalled == true)
        #expect(authorized == expected)
    }
}
