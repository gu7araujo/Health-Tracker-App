//
//  ScheduleNotificationsUseCase.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 02/28/26.
//

import Foundation

/// Use case for scheduling daily notification reminders.
///
/// Coordinates scheduling of lunch (1 PM) and evening (8 PM) notifications with
/// time-specific Portuguese-BR messages. Handles authorization checks and uses
/// debug-friendly timing in development builds.
///
/// Debug builds use testable times (2-3 minutes from now) for quick verification.
/// Release builds use production times (1 PM, 8 PM) matching user requirements.
///
/// `execute()` runs on the concurrent executor, never the main actor: clearing pending
/// notifications is a synchronous XPC call that can block for minutes (see `CancelNotificationsUseCase`).
final nonisolated class ScheduleNotificationsUseCase: Sendable {
    private let notificationService: NotificationServiceProtocol
    private let logger: LoggerProtocol
    private let appName: String?
    private let calendar: Calendar

    /// - Parameters:
    ///   - appName: The notification title; `nil` falls back to the `app_title` string.
    ///     `object(forInfoDictionaryKey:)` already returns the localized display name when one exists.
    ///   - calendar: The calendar whose time zone decides each reminder's day and time.
    init(
        notificationService: NotificationServiceProtocol,
        logger: LoggerProtocol,
        appName: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
        calendar: Calendar = .current
    ) {
        self.notificationService = notificationService
        self.logger = logger
        self.appName = appName
        self.calendar = calendar
    }

    /// Schedules 30 days of date-specific notifications (lunch and evening reminders).
    ///
    /// Checks authorization status before scheduling. If not authorized, returns
    /// gracefully without throwing (satisfies NOTIF-03 graceful degradation).
    ///
    /// Schedules 60 individual non-repeating notifications (30 days × 2 per day) with
    /// date-specific identifiers (e.g., "lunch-reminder-2026-02-28") to enable
    /// targeted cancellation without affecting future days.
    ///
    /// Debug builds use testable times (2-3 minutes from now) for today's notifications.
    /// Release builds use production times (1 PM, 8 PM).
    ///
    /// - Parameter now: The moment the 30-day window starts from.
    /// - Throws: An error if scheduling fails (e.g., system error)
    @concurrent func execute(now: Date = Date()) async throws {
        logger.debug("Scheduling notifications for next 30 days")

        // Check authorization (NOTIF-02)
        let status = await notificationService.authorizationStatus()
        guard status == .authorized || status == .ephemeral else {
            logger.warning("Not authorized to schedule notifications, skipping")
            return
        }

        // Clear any existing notifications before scheduling fresh (prevents duplicates)
        notificationService.cancelAllNotifications()

        // Schedule 30 days of notifications upfront
        let today = calendar.startOfDay(for: now)

        let targetDates = (0 ..< 30).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let title = appName ?? String(localized: "app_title")

        for targetDate in targetDates {
            let reminders = ReminderIdentifiers(forDayOf: targetDate, in: calendar)
            let (lunchComponents, eveningComponents) = notificationTiming(for: targetDate, now: now)

            // Schedule lunch notification (NOTIF-05, NOTIF-07)
            try await notificationService.scheduleNotification(
                identifier: reminders.lunch,
                title: title,
                body: String(localized: "notification_evening"),
                dateComponents: lunchComponents,
                repeats: false
            )

            // Schedule evening notification (NOTIF-06, NOTIF-08)
            try await notificationService.scheduleNotification(
                identifier: reminders.evening,
                title: title,
                body: String(localized: "notification_lunch"),
                dateComponents: eveningComponents,
                repeats: false
            )
        }

        logger.info("Successfully scheduled \(targetDates.count * 2) notifications")
    }

    // MARK: - Private Helpers

    /// Returns date components for lunch and evening notification timing for a specific date.
    ///
    /// Debug builds return testable times (2-3 minutes from now) for today's notifications.
    /// Future days use production times (1 PM, 8 PM). Release builds use production times for all days.
    ///
    /// - Parameters:
    ///   - date: The target date for the notification
    ///   - now: The current moment; in debug builds today's reminders fire 2-3 minutes after it
    /// - Returns: Tuple of (lunch, evening) DateComponents with full date (year, month, day, hour, minute)
    private func notificationTiming(for date: Date, now: Date) -> (lunch: DateComponents, evening: DateComponents) {
        #if DEBUG
            // Debug builds: testable times (NOTIF-23)
            // Use provided date with testable hour/minute
            let isToday = calendar.isDate(date, inSameDayAs: now)

            if isToday {
                // Today: 2-3 minutes from now for immediate testing
                let lunchDate = now.addingTimeInterval(120)
                let eveningDate = now.addingTimeInterval(180)

                let lunchComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: lunchDate)
                let eveningComponents = calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: eveningDate
                )

                return (lunchComponents, eveningComponents)
            } else {
                // Future days: use provided date with testable hours (13:00, 20:00)
                var lunchComponents = calendar.dateComponents([.year, .month, .day], from: date)
                lunchComponents.hour = 13
                lunchComponents.minute = 0

                var eveningComponents = calendar.dateComponents([.year, .month, .day], from: date)
                eveningComponents.hour = 20
                eveningComponents.minute = 0

                return (lunchComponents, eveningComponents)
            }
        #else
            // Release builds: production times (NOTIF-05, NOTIF-06)
            var lunchComponents = calendar.dateComponents([.year, .month, .day], from: date)
            lunchComponents.hour = 13
            lunchComponents.minute = 0

            var eveningComponents = calendar.dateComponents([.year, .month, .day], from: date)
            eveningComponents.hour = 20
            eveningComponents.minute = 0

            return (lunchComponents, eveningComponents)
        #endif
    }
}
