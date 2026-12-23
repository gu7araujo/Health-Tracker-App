//
//  MainView.swift
//  HealthTracker
//
//  Created by Gustavo Araujo Santos on 10/18/25.
//

import SwiftUI

struct MainView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = MainViewModel(repository: UITestingSupport.makeRepository())
    @State private var addingSection: HealthSection?
    @State private var editingMealId: UUID?
    @State private var editingWorkoutId: UUID?
    @State private var showAddSelectionAlert = false

    var body: some View {
        NavigationStack {
            List {
                datePickerSection
                MealsSectionView(
                    meals: viewModel.currentDayData?.meals ?? [],
                    editingMealId: $editingMealId,
                    onDelete: { viewModel.deleteMeal(withId: $0) },
                    onMove: { viewModel.moveMeal(fromOffsets: $0, toOffset: $1) }
                )
                WaterSectionView(
                    water: viewModel.currentDayData?.water ?? 0,
                    waterIntake: viewModel.waterIntake,
                    onUpdateWater: { viewModel.updateWater($0) }
                )
                WorkoutsSectionView(
                    workouts: viewModel.currentDayData?.workouts ?? [],
                    editingWorkoutId: $editingWorkoutId,
                    onDelete: { viewModel.deleteWorkout(withId: $0) },
                    onMove: { viewModel.moveWorkout(fromOffsets: $0, toOffset: $1) }
                )
                MoodSectionView(
                    currentMood: viewModel.currentDayData?.mood,
                    onUpdateMood: { viewModel.updateMood($0) }
                )
                .padding(.bottom, 8)
            }
            .navigationTitle(String(localized: "app_title"))
            .listStyle(.plain)
            .scrollIndicators(.hidden)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "add_button"), systemImage: "plus") {
                        showAddSelectionAlert = true
                    }
                    .accessibilityIdentifier(AccessibilityID.addRecordButton)
                }
            }
            .alert(String(localized: "add_record_title"), isPresented: $showAddSelectionAlert) {
                Button(String(localized: "meal_option")) { addingSection = .meal }
                Button(String(localized: "workout_option")) { addingSection = .workout }
                Button(String(localized: "cancel_button"), role: .cancel) {}
            } message: {
                Text(String(localized: "add_record_message"))
            }
        }
        .onFirstAppear { viewModel.loadData() }
        // App Intents write the store outside the view model; reload so a later save can't overwrite them
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .healthDataDidChange)) { _ in
            reload()
        }
        // Midnight or a new time zone while the app is open; reload so the strip moves to the new day
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            reload()
        }
        .alert(String(localized: "save_failed_title"), isPresented: $viewModel.saveFailed) {} message: {
            Text(String(localized: "save_failed_message"))
        }
        .sheet(item: $addingSection, onDismiss: reload) { section in
            AddEditModal(viewModel: viewModel, section: section, mealId: nil, workoutId: nil)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingMealId, onDismiss: reload) { mealId in
            AddEditModal(viewModel: viewModel, section: .meal, mealId: mealId, workoutId: nil)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingWorkoutId, onDismiss: reload) { workoutId in
            AddEditModal(viewModel: viewModel, section: .workout, mealId: nil, workoutId: workoutId)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    /// Reloads. A new day waits while a sheet is open, and the sheet's `onDismiss` reloads again to move to it.
    private func reload() {
        viewModel.loadData(isEditing: addingSection != nil || editingMealId != nil || editingWorkoutId != nil)
    }

    // MARK: - Date Picker Section

    private var datePickerSection: some View {
        VStack {
            CalendarStrip(selectedDate: $viewModel.selectedDate, today: viewModel.today, days: viewModel.days)
                .id(CalendarStrip.startOfWeek(containing: viewModel.today))
            if let explanation = viewModel.currentDayExplanation,
               viewModel.currentDayStatus != .noData,
               viewModel.currentDayStatus != .incomplete,
               viewModel.currentDayStatus != .optimal
            {
                Text(explanation)
                    .font(.callout)
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.top, 28)
                    .transition(.opacity)
            }
        }
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 15, leading: 0, bottom: 23, trailing: 0))
        .animation(.easeInOut(duration: 0.2), value: viewModel.currentDayStatus)
    }
}
