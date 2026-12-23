//
//  CalendarStrip.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import SwiftUI

/// A horizontally scrollable calendar strip showing days of the week.
struct CalendarStrip: View {
    @Binding var selectedDate: Date
    let today: Date
    let days: [DayData]

    @State private var dates: [Date]
    @State private var isLoadingPast = false
    @State private var needsMorePastDates = false
    // periphery:ignore - used only via $binding (iOS 27 @State macro)
    /// The first day of the week on screen. Starts on the current week, so the strip's first layout
    /// already shows it, and SwiftUI keeps that week in place when earlier weeks are prepended.
    @State private var visibleWeekStart: Date?
    @ScaledMetric(relativeTo: .title3) private var stripHeight: CGFloat = 65

    /// Calendar configuration using system locale and timezone, with Monday as first day of week.
    private static var brazilianCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale.current
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = 2 // Monday as first day of week
        return calendar
    }

    private var brazilianCalendar: Calendar {
        Self.brazilianCalendar
    }

    /// The strip builds its weeks once, from the `today` it is created with: give it the identity
    /// `startOfWeek(containing: today)`, so a new week creates a new strip.
    init(selectedDate: Binding<Date>, today: Date, days: [DayData]) {
        _selectedDate = selectedDate
        self.today = today
        self.days = days
        let calendar = Self.brazilianCalendar
        let startOfCurrentWeek = Self.startOfWeek(containing: today)
        _dates = State(initialValue: startOfCurrentWeek.map { Self.initialDates(from: $0, calendar: calendar) } ?? [])
        _visibleWeekStart = State(initialValue: startOfCurrentWeek)
    }

    static func startOfWeek(containing date: Date) -> Date? {
        brazilianCalendar.dateInterval(of: .weekOfYear, for: date)?.start
    }

    var body: some View {
        GeometryReader { outerGeometry in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(dates, id: \.self) { date in
                        let isSelected = brazilianCalendar.isDate(date, inSameDayAs: selectedDate)
                        let isFuture = isFutureDate(date)
                        let status = dayStatus(for: date)
                        CalendarStripDay(
                            weekdayLetter: weekdayLetter(from: date),
                            dayNumber: dayNumber(from: date),
                            isSelected: isSelected,
                            isFuture: isFuture,
                            status: status
                        ) {
                            selectedDate = date
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(AccessibilityID.calendarDay(offset: dayOffset(for: date)))
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        .frame(width: outerGeometry.size.width / 7)
                        .onAppear {
                            checkAndLoadPast(for: date)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $visibleWeekStart, anchor: .leading)
            .accessibilityIdentifier(AccessibilityID.calendarStrip)
        }.frame(height: stripHeight)
    }

    // MARK: - Date Formatting

    private func isFutureDate(_ date: Date) -> Bool {
        let calendar = brazilianCalendar
        let normalizedDate = calendar.startOfDay(for: date)
        let normalizedToday = calendar.startOfDay(for: today)
        return normalizedDate > normalizedToday
    }

    private func dayStatus(for date: Date) -> DayStatus {
        guard let dayData = days.first(where: { brazilianCalendar.isDate($0.date, inSameDayAs: date) }) else {
            return .noData
        }
        return dayData.status
    }

    private func weekdayLetter(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "EEEEE" // Single letter weekday initial
        return formatter.string(from: date)
    }

    private func dayNumber(from date: Date) -> Int {
        brazilianCalendar.component(.day, from: date)
    }

    /// Offset in days from today (-1 yesterday, 0 today, 1 tomorrow), used for accessibility identifiers.
    private func dayOffset(for date: Date) -> Int {
        let calendar = brazilianCalendar
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: today),
            to: calendar.startOfDay(for: date)
        ).day ?? 0
    }

    // MARK: - Date Loading

    /// Last week and the current week, the strip's dates before any past week is loaded.
    private static func initialDates(from startOfWeek: Date, calendar: Calendar) -> [Date] {
        var tempDates: [Date] = []

        // Load PAST week (7 days before current week)
        for dayOffset in -7 ..< 0 {
            if let date = calendar.date(byAdding: .day, value: dayOffset, to: startOfWeek) {
                tempDates.append(date)
            }
        }

        // Load CURRENT week (7 days starting from current week)
        for dayOffset in 0 ..< 7 {
            if let date = calendar.date(byAdding: .day, value: dayOffset, to: startOfWeek) {
                tempDates.append(date)
            }
        }

        return tempDates
    }

    private func checkAndLoadPast(for date: Date) {
        // Find the index of the appearing date in the array
        guard let index = dates.firstIndex(where: { brazilianCalendar.isDate($0, inSameDayAs: date) }) else {
            return
        }

        // Load more when user sees one of the first 3 dates in the list
        guard index < 3 else { return }

        if isLoadingPast {
            // Mark that we need more dates after current load finishes
            needsMorePastDates = true
        } else {
            loadPastWeeks()
        }
    }

    private func loadPastWeeks() {
        guard let firstDate = dates.first else { return }
        isLoadingPast = true
        needsMorePastDates = false

        let calendar = brazilianCalendar
        var newDates: [Date] = []

        // Load 1 week (7 days) before the current first date
        for dayOffset in (1 ... 7).reversed() {
            if let date = calendar.date(byAdding: .day, value: -dayOffset, to: firstDate) {
                newDates.append(date)
            }
        }

        dates = newDates + dates

        // Small delay before allowing next load, then check if more needed
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            isLoadingPast = false
            if needsMorePastDates {
                loadPastWeeks()
            }
        }
    }
}

// MARK: - Calendar Strip Day

/// Individual day view in the calendar strip.
struct CalendarStripDay: View {
    let weekdayLetter: String
    let dayNumber: Int
    let isSelected: Bool
    let isFuture: Bool
    let status: DayStatus
    let onTap: () -> Void

    @ScaledMetric(relativeTo: .title3) private var circleSize: CGFloat = 30

    var body: some View {
        VStack {
            Text(weekdayLetter)
                .font(.title3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, circleSize * 0.07) // keeps a wide letter (W, M) inside the circle
                // A day is a seventh of the screen wide, which is less than the circle at the largest text sizes
                .frame(maxWidth: circleSize)
                .frame(height: circleSize)
                .background(circleBackground)
                .foregroundColor(isFuture ? .gray : .primary)

            ZStack {
                Text(verbatim: "0").hidden() // holds the full line height when the number shrinks to fit
                Text("\(dayNumber)")
                    .fontWeight(isSelected ? .bold : .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundColor(isFuture ? .gray : .primary)
            }
            .font(.title3)
        }
        .padding(.horizontal, 1) // the ring's stroke draws 1 pt outside the circle
        .onTapGesture {
            if !isFuture {
                onTap()
            }
        }
    }

    @ViewBuilder
    private var circleBackground: some View {
        if !isFuture, let circleColor = status.color {
            if status == .incomplete {
                // Right-half semicircle for incomplete days
                RightSemicircle()
                    .stroke(circleColor, lineWidth: 2)
            } else {
                // Full circle for complete days
                Circle()
                    .fill(Color.clear)
                    .overlay(
                        Circle()
                            .stroke(circleColor, lineWidth: 2)
                    )
            }
        }
    }
}

// MARK: - Right Semicircle Shape

/// A shape that draws only the right half of a circle (from top to bottom).
nonisolated struct RightSemicircle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2

        // Draw arc from top (270°) to bottom (90°) on the right side
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(90),
            clockwise: false
        )

        return path
    }
}

#Preview {
    CalendarStrip(selectedDate: .constant(Date()), today: Date(), days: [])
}
