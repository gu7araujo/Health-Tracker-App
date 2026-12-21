//
//  MockLogger.swift
//  HealthTrackerTests
//
//  Created by Gustavo Araujo Santos on 03/01/26.
//

import Foundation
@testable import HealthTracker
import Synchronization

/// Mock implementation of LoggerProtocol for unit testing.
///
/// This mock allows tests to verify logging behavior without interacting with
/// the real OSLog system. It captures all log messages and provides helper
/// methods for assertions.
///
/// Tests can:
/// - Verify specific messages were logged at specific levels
/// - Check that no errors were logged
/// - Inspect all captured messages
final nonisolated class MockLogger: LoggerProtocol {
    // MARK: - Captured Messages

    var debugMessages: [String] {
        messages.withLock { $0.debug }
    }

    var infoMessages: [String] {
        messages.withLock { $0.info }
    }

    var warningMessages: [String] {
        messages.withLock { $0.warning }
    }

    var errorMessages: [String] {
        messages.withLock { $0.error }
    }

    private struct Messages {
        var debug: [String] = []
        var info: [String] = []
        var warning: [String] = []
        var error: [String] = []
    }

    /// `CancelNotificationsUseCase` logs from parallel off-main calls.
    private let messages = Mutex(Messages())

    // MARK: - LoggerProtocol Implementation

    func debug(_ message: String) {
        messages.withLock { $0.debug.append(message) }
    }

    func info(_ message: String) {
        messages.withLock { $0.info.append(message) }
    }

    func warning(_ message: String) {
        messages.withLock { $0.warning.append(message) }
    }

    func error(_ message: String) {
        messages.withLock { $0.error.append(message) }
    }

    // MARK: - Test Helpers

    /// Check if a message was logged at the specified level.
    ///
    /// - Parameters:
    ///   - level: The log level to check
    ///   - substring: A substring to search for in messages
    /// - Returns: true if any message at the level contains the substring
    func didLog(level: LogLevel, containing substring: String) -> Bool {
        let messages: [String] = switch level {
        case .debug: debugMessages
        case .info: infoMessages
        case .warning: warningMessages
        case .error: errorMessages
        }
        return messages.contains { $0.contains(substring) }
    }
}

/// Log levels for MockLogger test helpers.
enum LogLevel {
    case debug
    case info
    case warning
    case error
}
