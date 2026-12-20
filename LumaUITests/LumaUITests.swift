import Testing
import XCUIAutomation

@MainActor
struct LumaUITests {
    @Test func firstLaunchAndPreview() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        defer { app.terminate() }
        let welcome = app.buttons["explore"]
        try #require(welcome.waitForExistence(timeout: 10))
        try #require(welcome.wait(for: \.isHittable, toEqual: true, timeout: 10))
        welcome.click()
        try #require(welcome.waitForNonExistence(timeout: 5))
        let preview = app.buttons["preview-detail"]
        try #require(preview.waitForExistence(timeout: 12))
        Attachment.record([UInt8](app.windows.firstMatch.screenshot().pngRepresentation), named: "Gallery.png")
        preview.click()
        #expect(app.buttons["set-desktop"].waitForExistence(timeout: 5))
        Attachment.record([UInt8](app.windows.firstMatch.screenshot().pngRepresentation), named: "Preview.png")
        let lock = app.buttons["Set Lock Screen…"]
        try #require(lock.waitForExistence(timeout: 5))
        lock.click()
        // With integration off, this must lead to review, never a file change.
        #expect(app.descendants(matching: .any)["enable-lock"].waitForExistence(timeout: 5))
        let check = app.buttons["check-aerial"]
        try #require(check.waitForExistence(timeout: 5))
        #expect(check.isEnabled)
        let review = app.buttons["review-replacement"]
        try #require(review.waitForExistence(timeout: 5))
        #expect(!review.isEnabled)
        Attachment.record([UInt8](app.windows.firstMatch.screenshot().pngRepresentation), named: "LockSetup.png")
    }
}
