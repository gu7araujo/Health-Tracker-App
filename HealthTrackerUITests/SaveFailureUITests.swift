//
//  SaveFailureUITests.swift
//  HealthTrackerUITests
//

import XCTest

/// Launches on a store the app can't write (`-uiTestingUnwritableStore`), so every save fails (#256).
final class SaveFailureUITests: HealthTrackerUITestCase {
    override func launchApp() {
        launch(language: "en", locale: "en_GB")
    }

    func testFailedSaveTellsTheUserInEnglishAndPortuguese() {
        XCTContext.runActivity(named: "English, saving a meal from its sheet") { _ in
            addMeal(items: ["Oatmeal"])
            dismissAlert(titled: EnglishLabel.saveFailedTitle)
            assertNotExists(element(AccessibilityID.mealCard(0)))
        }

        XCTContext.runActivity(named: "Portuguese") { _ in
            app.terminate()
            launch(language: "pt-BR", locale: "pt_BR")
            let good = app.buttons[AccessibilityID.moodButtonGood]
            scrollTo(good)
            assertExists(good).tap()
            dismissAlert(titled: "Alteração não salva")
            let cleared = waitUntil { (try? good.snapshot())?.isSelected == false }
            XCTAssertTrue(cleared, "The mood that wasn't saved still shows as selected")
        }
    }

    private func launch(language: String, locale: String) {
        app = XCUIApplication()
        app.launchArguments += [
            "-uiTesting", "-uiTestingUnwritableStore", "-AppleLanguages", "(\(language))", "-AppleLocale", locale
        ]
        launchRetryingOnce { app.launch() }
    }

    private func dismissAlert(titled title: String) {
        let alert = assertExists(app.alerts[title])
        alert.buttons.firstMatch.tap()
        assertNotExists(alert)
    }
}
