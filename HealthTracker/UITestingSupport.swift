//
//  UITestingSupport.swift
//  HealthTracker
//

import Foundation

/// Hooks for running the app under XCUITest with isolated, deterministic state.
enum UITestingSupport {
    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
    }

    /// True when the app is only the host process for the unit-test bundle.
    static let isHostingUnitTests = hostsUnitTests(environment: ProcessInfo.processInfo.environment)

    /// Production startup (migration, permission prompt) is skipped under UI or unit tests.
    static var skipsStartup: Bool {
        isActive || isHostingUnitTests
    }

    static func hostsUnitTests(environment: [String: String]) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil
    }

    /// One temp directory per launch, so the app and the App Intents it runs share the same isolated store.
    private static let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("uitest-\(UUID().uuidString)", isDirectory: true)

    /// Production repository, or one backed by this launch's temp directory when UI testing.
    /// With `-uiTestingUnwritableStore` too, every save fails: no directory can be created under `/dev/null`.
    static func makeRepository() -> HealthDataRepositoryProtocol {
        guard isActive else { return HealthDataRepository() }
        let unwritable = ProcessInfo.processInfo.arguments.contains("-uiTestingUnwritableStore")
        let store = unwritable ? URL(filePath: "/dev/null/store") : directory
        return HealthDataRepository(dataSource: ICloudDriveDataSource(directoryOverride: store))
    }
}
