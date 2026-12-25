import XCTest

/// Drives the real app. `-pref.*` launch arguments override the saved settings for one launch.
@MainActor
final class PracticeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(session: String, voice: String = "en-f", backdrop: String = "fireflies") {
        app = XCUIApplication()
        app.launchArguments = ["-pref.sessionId", session, "-pref.voiceId", voice,
                               "-pref.backdrop", backdrop, "-pref.musicEnabled", "YES", "-pref.musicOnly", "NO",
                               "-pref.lengths", "{}"]
        app.launch()
    }

    private var title: XCUIElement { app.staticTexts["practice.title"] }

    private func expectTitle(_ text: String, line: UInt = #line) {
        let ok = expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: title)
        let result = XCTWaiter().wait(for: [ok], timeout: 5)
        XCTAssertEqual(result, .completed, "title is \(title.label), expected \(text)", line: line)
    }

    private func pick(_ menu: String, _ item: String, line: UInt = #line) {
        app.buttons[menu].firstMatch.tap()
        let row = app.buttons[item].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no “\(item)” in the menu", line: line)
        row.tap()
    }

    private func shoot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }

    /// Seconds left, read from the label next to the scrubber ("-9:58").
    private func remaining() -> Int {
        let label = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "-[0-9]+:[0-9]{2}")).firstMatch.label
        let p = label.dropFirst().split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : -1
    }

    func testClockWorksForEveryPractice() {
        let cases: [(String, String, [Int])] = [("original", "Mindfulness", [5, 15, 20, 10]),
                                                ("awareness10", "Breathing", [5, 15, 20, 10]),
                                                ("sitting10", "Sitting", [15, 20, 30, 10]),
                                                ("meditation10", "Meditation", [20, 30, 60, 10])]
        for (id, name, lengths) in cases {
            launch(session: id)
            expectTitle("\(name) - 10 mins")
            XCTAssertEqual(remaining(), 600)
            for m in lengths {
                pick("practice.length", "\(m) mins")
                expectTitle("\(name) - \(m) mins")
                XCTAssertEqual(remaining(), m * 60)
            }
        }
    }

    func testPracticeMenuTitles() {
        launch(session: "sitting10")
        app.buttons["practice.menu"].firstMatch.tap()
        for t in ["Mindfulness - 10 mins", "Breathing - 10 mins", "Breathing - 5 mins", "Sitting - 10 mins",
                  "Meditation - 10 mins", "Meditation - 20 mins", "Meditation - 30 mins", "Meditation - 60 mins"] {
            XCTAssertTrue(app.buttons[t].firstMatch.waitForExistence(timeout: 5), t)
        }
        shoot("menu-en")
        app.buttons["Meditation - 60 mins"].firstMatch.tap()
        expectTitle("Meditation - 60 mins")
        XCTAssertEqual(remaining(), 3600)
    }

    func testMeditationMusicAndLengthWhileRunning() {
        launch(session: "meditation10")
        expectTitle("Meditation - 10 mins")
        XCTAssertTrue(app.staticTexts["Music on"].exists)
        let before = Date()
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10))
        let started = Date()
        sleep(3)
        app.buttons["practice.music"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Music off · silent"].waitForExistence(timeout: 10))
        app.buttons["practice.music"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Music on"].waitForExistence(timeout: 10))
        for m in [30, 10, 60] {                            // menus must take taps while time runs
            pick("practice.length", "\(m) mins")
            expectTitle("Meditation - \(m) mins")
        }
        pick("practice.length", "20 mins")                 // must not interrupt the sit
        expectTitle("Meditation - 20 mins")
        XCTAssertTrue(app.buttons["Stop"].exists)
        // The sit went on from where it was: time left matches the real time since Start.
        let most = 1200 - Date().timeIntervalSince(started)
        let left = Double(remaining())
        let least = 1200 - Date().timeIntervalSince(before)
        XCTAssertTrue((least - 3...most + 3).contains(left), "\(least)...\(most): \(left)")
        app.tabBars.buttons["Settings"].tap()              // nor must a visit to Settings
        app.tabBars.buttons["Practice"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10))
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 10))
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        XCTAssertEqual(remaining(), 1200)
    }

    /// The closing plays out and the session ends by itself: scrub near the end and wait.
    func testSessionEndsItself() {
        for id in ["meditation10", "awareness10"] {
            launch(session: id)
            app.buttons["Start"].tap()
            XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10))
            app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.93)
            let left = remaining()
            XCTAssertTrue((3..<120).contains(left), "\(left)")
            XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: TimeInterval(left + 20)), id)
        }
    }

    func testChineseVoiceSwitchesTheApp() {
        launch(session: "awareness10")
        app.tabBars.buttons["Settings"].tap()
        app.buttons["中文 · 女声"].firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["设置"].waitForExistence(timeout: 5))
        shoot("settings-zh")
        app.swipeUp(); shoot("settings-zh-2"); app.swipeUp(); shoot("settings-zh-3")
        app.tabBars.buttons["反馈"].tap(); shoot("feedback-zh")
        app.tabBars.buttons["关于"].tap(); shoot("about-zh")
        app.tabBars.buttons["练习"].tap()
        expectTitle("呼吸 - 10 分钟")
        shoot("practice-zh")
        app.buttons["practice.menu"].firstMatch.tap()
        XCTAssertTrue(app.buttons["冥想 - 60 分钟"].firstMatch.waitForExistence(timeout: 5))
        shoot("menu-zh")
        app.buttons["冥想 - 60 分钟"].firstMatch.tap()
        expectTitle("冥想 - 60 分钟")
        XCTAssertTrue(app.buttons["开始"].exists)
        app.tabBars.buttons["设置"].tap()
        app.swipeDown(); app.swipeDown()
        app.buttons["English · Female"].firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 5))
    }

    /// App Store shots (6.9-inch simulator with a clean status bar).
    func testStoreScreenshots() {
        launch(session: "awareness10", backdrop: "aurora")
        expectTitle("Breathing - 10 mins"); sleep(2); shoot("01_practice")
        launch(session: "meditation20", backdrop: "starryNight")
        app.buttons["Start"].tap(); sleep(4); shoot("02_meditation")
        app.buttons["Stop"].tap()
        launch(session: "meditation10", backdrop: "oceanWaves")
        app.buttons["practice.menu"].firstMatch.tap(); sleep(1); shoot("03_practices")
        launch(session: "sitting10")
        app.tabBars.buttons["Settings"].tap(); sleep(1); shoot("04_settings")
        app.swipeUp(); sleep(1); shoot("05_music")
        launch(session: "awareness10", voice: "zh-f", backdrop: "breathingOrb")
        sleep(2); shoot("06_chinese")
    }
}
