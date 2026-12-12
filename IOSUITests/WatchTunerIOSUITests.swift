import XCTest

@MainActor
final class WatchTunerIOSUITests: XCTestCase {
    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["audio-toggle"].waitForExistence(timeout: 10))
        return app
    }

    private func select(_ mode: String, in app: XCUIApplication) {
        app.segmentedControls["mode-picker"].buttons[mode].tap()
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func expectTransport(_ title: String, in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["audio-toggle"].wait(for: \.label, toEqual: title, timeout: 8))
    }

    private func setProfile(_ profile: String, in app: XCUIApplication) {
        app.buttons["profile-settings"].tap()
        let choice = app.buttons["profile-\(profile)"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        app.buttons["profiles-done"].tap()
        XCTAssertTrue(element("current-profile", in: app).wait(for: \.label, toEqual: profile, timeout: 5))
    }

    func testIdleTunerAndProfilePersistence() {
        let app = launch()
        expectTransport("Listen", in: app)
        let reading = element("tuner-reading", in: app)
        XCTAssertTrue(["Tap Listen to begin", "Microphone access is off"].contains(reading.value as? String ?? ""))
        let original = element("current-profile", in: app).label
        let selected = original == "Guitar" ? "Piano" : "Guitar"
        setProfile(selected, in: app)
        app.terminate()
        app.launch()
        expectTransport("Listen", in: app)
        XCTAssertEqual(element("current-profile", in: app).label, selected)
        setProfile(original, in: app)
    }

    func testConcertPitchPersistsAndOnlyRetunesNamedTones() {
        let app = launch()
        let reference = element("tuner-reference", in: app)
        func choose(_ value: Int) {
            app.buttons["profile-settings"].tap()
            let preset = app.buttons["reference-\(value)"]
            if !preset.isHittable { app.swipeUp() }
            preset.tap()
            app.buttons["profiles-done"].tap()
        }
        XCTAssertEqual(reference.label, "A4 = 440 Hz")
        select("Tone", in: app)
        let field = app.textFields["frequency-input"]
        app.buttons["tone-note"].tap()
        app.buttons["A4"].tap()
        field.tap()
        app.buttons["clear-frequency"].tap()
        field.typeText("8001")
        app.buttons["apply-frequency"].tap()
        XCTAssertTrue(app.staticTexts["frequency-error"].waitForExistence(timeout: 3))
        choose(432)
        XCTAssertEqual(field.value as? String, "432")
        XCTAssertFalse(app.staticTexts["frequency-error"].exists)
        XCTAssertEqual(app.buttons["tone-note"].label, "A4")
        expectTransport("Play tone", in: app)
        app.terminate()
        app.launch()
        XCTAssertTrue(reference.wait(for: \.label, toEqual: "A4 = 432 Hz", timeout: 5))
        select("Tone", in: app)
        XCTAssertEqual(field.value as? String, "440")
        choose(442)
        XCTAssertEqual(field.value as? String, "440")
        choose(440)
        select("Tuner", in: app)
        XCTAssertEqual(reference.label, "A4 = 440 Hz")
        expectTransport("Listen", in: app)
    }

    func testPlayByNoteAndReturnToLiteralFrequency() {
        let app = launch(["-concertPitchHz", "440"])
        select("Tone", in: app)
        let note = app.buttons["tone-note"]
        let field = app.textFields["frequency-input"]
        note.tap()
        app.buttons["C4"].tap()
        XCTAssertEqual(field.value as? String, "261.63")
        element("tone-octave", in: app).tap()
        app.buttons["Octave 5"].tap()
        XCTAssertEqual(field.value as? String, "523.25")
        XCTAssertEqual(note.label, "C5")
        field.tap()
        app.buttons["apply-frequency"].tap()
        XCTAssertEqual(note.label, "C5")
        field.tap()
        app.buttons["clear-frequency"].tap()
        field.typeText("523.25")
        app.buttons["apply-frequency"].tap()
        XCTAssertEqual(note.label, "Choose note")
        note.tap()
        app.buttons["A5"].tap()
        XCTAssertEqual(note.label, "A5")
        let preset = app.buttons["preset-440"]
        if !preset.isHittable { app.swipeUp() }
        preset.tap()
        XCTAssertEqual(note.label, "Choose note")
        XCTAssertEqual(field.value as? String, "440")
        expectTransport("Play tone", in: app)
    }

    func testApplyingUnchangedFrequencyDismissesEditor() {
        let app = launch()
        select("Tone", in: app)
        let field = app.textFields["frequency-input"]
        let apply = app.buttons["apply-frequency"]
        field.tap()
        XCTAssertTrue(apply.waitForExistence(timeout: 3))
        apply.tap()
        // This control follows field focus even with a hardware keyboard.
        XCTAssertTrue(apply.waitForNonExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "440")
        expectTransport("Play tone", in: app)
    }

    func testFractionalToneAndInvalidDraft() {
        let app = launch()
        select("Tone", in: app)
        let field = app.textFields["frequency-input"]
        field.tap()
        app.buttons["clear-frequency"].tap()
        field.typeText("440.125")
        app.buttons["apply-frequency"].tap()
        XCTAssertEqual(field.value as? String, "440.13")
        XCTAssertEqual(app.sliders["frequency-slider"].value as? String, "440.13 hertz")

        field.tap()
        app.buttons["clear-frequency"].tap()
        field.typeText("8001")
        app.buttons["audio-toggle"].tap()
        XCTAssertTrue(app.staticTexts["frequency-error"].waitForExistence(timeout: 3))
        expectTransport("Play tone", in: app)
        select("Tuner", in: app)
        select("Tone", in: app)
        XCTAssertFalse(app.staticTexts["frequency-error"].exists)
        XCTAssertEqual(field.value as? String, "440.13")
    }

    func testMetronomeFavoritePersistsAndRecallsSilently() {
        let app = launch()
        select("Metronome", in: app)
        let name = "waltz " + UUID().uuidString.prefix(6).lowercased()
        let tempo = element("bpm-value", in: app)
        app.buttons["tempo-stepper-Increment"].tap()
        XCTAssertEqual(tempo.value as? String, "121 beats per minute")
        let favorites = app.buttons["favorites"]
        favorites.tap()
        let field = app.textFields["favorite-name"]
        field.tap()
        field.typeText(name)
        app.buttons["favorite-save"].tap()
        let recall = app.buttons["recall-\(name)"]
        XCTAssertTrue(recall.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        select("Metronome", in: app)
        XCTAssertEqual(tempo.value as? String, "120 beats per minute")
        app.buttons["tap-tempo"].tap()
        favorites.tap()
        XCTAssertTrue(recall.waitForExistence(timeout: 5))
        recall.tap()
        XCTAssertTrue(app.buttons["favorites-done"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(tempo.value as? String, "121 beats per minute")
        expectTransport("Start metronome", in: app)
        XCTAssertEqual(app.buttons["tap-tempo"].label, "Tap tempo")
        favorites.tap()
        app.buttons["delete-\(name)"].tap()
        XCTAssertTrue(recall.waitForNonExistence(timeout: 5))
        app.buttons["favorites-done"].tap()
    }

    func testTapTempoRequiresExplicitPlaybackAndResetsAcrossModes() {
        let app = launch()
        select("Metronome", in: app)
        let tap = app.buttons["tap-tempo"]
        tap.tap()
        XCTAssertEqual(tap.label, "Tap again")
        tap.tap()
        XCTAssertEqual(tap.label, "Tap tempo")
        expectTransport("Start metronome", in: app)
        select("Tone", in: app)
        select("Metronome", in: app)
        tap.tap()
        XCTAssertEqual(tap.label, "Tap again")
        expectTransport("Start metronome", in: app)
    }

    #if targetEnvironment(simulator)
    func testPitchHistoryRequiresOptInAndClearsAcrossTuningChanges() {
        let app = launch(["--test-a2", "-concertPitchHz", "440"])
        let original = element("current-profile", in: app).label
        setProfile("Guitar", in: app)
        let trace = element("pitch-trace", in: app)
        let toggle = app.switches["pitch-history"]
        func toggleHistory() {
            if !toggle.isHittable { app.swipeUp() }
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        XCTAssertFalse(trace.exists)
        toggleHistory()
        XCTAssertTrue(trace.waitForExistence(timeout: 5))
        XCTAssertEqual(trace.value as? String, "No recent pitch")
        expectTransport("Listen", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Stop", in: app)
        XCTAssertTrue((trace.value as? String ?? "").contains("Range"))
        let target = app.buttons["guitar-target"]
        if !target.isHittable { app.swipeDown() }
        target.tap()
        app.buttons["String 5 · A2"].tap()
        XCTAssertEqual(trace.value as? String, "No recent pitch")
        app.buttons["audio-toggle"].tap()
        expectTransport("Listen", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Stop", in: app)
        XCTAssertTrue((trace.value as? String ?? "").contains("Range"))
        app.buttons["audio-toggle"].tap()
        expectTransport("Listen", in: app)
        XCTAssertEqual(trace.value as? String, "No recent pitch")
        toggleHistory()
        XCTAssertTrue(trace.waitForNonExistence(timeout: 5))
        setProfile(original, in: app)
    }

    func testGuitarTargetKeepsDetectedNoteAndResetsWithProfile() {
        let app = launch(["--test-a2", "-concertPitchHz", "440"])
        let original = element("current-profile", in: app).label
        setProfile("Guitar", in: app)
        let target = app.buttons["guitar-target"]
        XCTAssertEqual(target.label, "String · Auto")
        target.tap()
        app.buttons["String 5 · A2"].tap()
        expectTransport("Listen", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Stop", in: app)
        let reading = element("tuner-reading", in: app)
        XCTAssertTrue((reading.value as? String ?? "").contains("Target string 5 · A2, A2, 110.0 hertz, In tune"))
        target.tap()
        app.buttons["String 6 · E2"].tap()
        let locked = reading.value as? String ?? ""
        XCTAssertTrue(locked.contains("A2, 110.0 hertz, Sharp, +500.0 cents"), locked)
        XCTAssertTrue(locked.contains("Outside meter range"), locked)
        app.buttons["audio-toggle"].tap()
        setProfile("Piano", in: app)
        XCTAssertFalse(target.exists)
        setProfile("Guitar", in: app)
        XCTAssertEqual(target.label, "String · Auto")
        setProfile(original, in: app)
    }

    // The simulator mutes playback at the render boundary. Never request the mic.
    func testMutedPlaybackStopsOnModeSwitchAndExplicitStop() {
        let app = launch()
        select("Tone", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Stop", in: app)
        select("Metronome", in: app)
        expectTransport("Start metronome", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Stop", in: app)
        app.buttons["tap-tempo"].tap()
        app.buttons["tap-tempo"].tap()
        expectTransport("Stop", in: app)
        app.buttons["audio-toggle"].tap()
        expectTransport("Start metronome", in: app)
        select("Tuner", in: app)
        expectTransport("Listen", in: app)
    }
    #endif
}
