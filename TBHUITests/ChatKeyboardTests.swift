import XCTest

/// Opens a chat screen (no sign-in needed), taps the message box and types.
/// The keyboard must stay open, the box must sit above it, and long text must wrap.
final class ChatKeyboardTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testLegacyFieldIOS15() { run(legacy: true) }
    func testModernField() { run(legacy: false) }

    private func run(legacy: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestChat"] + (legacy ? ["-UITestLegacyField"] : [])
        app.launch()

        let input = app.descendants(matching: .any).matching(identifier: "chatInput").firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 15), "message box not found")
        snap(app, "1 opened")
        let startHeight = input.frame.height

        input.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "keyboard did not open")
        // Give layout, animations and any stray focus changes time to fight.
        Thread.sleep(forTimeInterval: 2.5)
        snap(app, "2 after tap")
        print("UITEST[\(legacy ? "legacy" : "modern")] after tap: keyboard.exists=\(keyboard.exists) kb=\(keyboard.frame) input=\(input.frame) hasFocus=\(input.value(forKey: "hasKeyboardFocus") ?? "?")")
        if !keyboard.exists { print(app.debugDescription) }
        XCTAssertTrue(keyboard.exists, "keyboard closed by itself after the tap")
        XCTAssertLessThanOrEqual(input.frame.maxY, keyboard.frame.minY + 1,
                                 "message box is hidden behind the keyboard (box \(input.frame), keyboard \(keyboard.frame))")

        input.typeText("Salut, ceci est un long message pour vérifier que le texte passe bien à la ligne dans la zone de saisie")
        Thread.sleep(forTimeInterval: 1.5)
        snap(app, "3 after typing")
        print("UITEST[\(legacy ? "legacy" : "modern")] after typing: keyboard.exists=\(keyboard.exists) kb=\(keyboard.frame) input=\(input.frame) value=\(String(describing: input.value))")
        XCTAssertTrue(keyboard.exists, "keyboard closed while typing")
        XCTAssertGreaterThan(input.frame.height, startHeight + 10, "box did not grow for multi-line text (\(input.frame))")
        XCTAssertLessThanOrEqual(input.frame.maxX, app.windows.firstMatch.frame.maxX, "box runs off screen (\(input.frame))")
        XCTAssertLessThanOrEqual(input.frame.maxY, keyboard.frame.minY + 1, "box hidden after typing")

        // Send, then write a second message: the keyboard must still be usable.
        let send = app.buttons["chatSend"]
        if send.exists { send.tap() }
        Thread.sleep(forTimeInterval: 1.5)
        print("UITEST[\(legacy ? "legacy" : "modern")] after send: keyboard.exists=\(keyboard.exists) input=\(input.frame)")
        if !keyboard.exists { input.tap(); XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "keyboard did not reopen") }
        input.typeText("Deuxième")
        Thread.sleep(forTimeInterval: 3)
        snap(app, "4 second message")
        XCTAssertTrue(keyboard.exists, "keyboard closed on the second message")
        XCTAssertEqual(input.value as? String, "Deuxième", "second message text missing (\(String(describing: input.value)))")
    }

    private func snap(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
