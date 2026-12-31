import XCTest

@MainActor
final class MadarUITests: XCTestCase {
  private let app = XCUIApplication(bundleIdentifier: "org.madar.editor")

  private func capture(_ name: String) {
    let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }

  private func control(_ identifier: String) throws -> XCUIElement {
    let item = app.buttons["madar." + identifier].firstMatch
    let ready = NSPredicate(format: "exists == true AND hittable == true AND enabled == true")
    let result = XCTWaiter.wait(
      for: [XCTNSPredicateExpectation(predicate: ready, object: item)], timeout: 45)
    if result != .completed {
      capture("failed-" + identifier)
      XCTFail("Missing or covered control: " + identifier)
      throw NSError(domain: "MadarUITests", code: 1)
    }
    XCTAssertGreaterThanOrEqual(item.frame.height, 43.9)
    XCTAssertGreaterThanOrEqual(item.frame.width, 43.9)
    return item
  }

  private func exercise(_ language: String) throws {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
    app.launchArguments = [
      "-AppleLanguages", "(" + language + ")", "-AppleLocale", language == "ar" ? "ar_SA" : "en_US",
    ]
    app.launch()
    defer {
      app.terminate()
      XCUIDevice.shared.orientation = .portrait
    }
    let new = try control("new")
    _ = try control("open")
    XCTAssertEqual(app.tabBars.buttons.count, 3)
    capture(language + "-home")
    new.tap()
    _ = try control("back")
    _ = try control("undo")
    _ = try control("redo")
    _ = try control("number")
    capture(language + "-model")
    try control("camera").tap()
    capture(language + "-camera")
    XCUIDevice.shared.orientation = .landscapeLeft
    try control("timeline").tap()
    capture(language + "-timeline-wide")
    try control("export").tap()
    _ = try control("exportClose")
    capture(language + "-export-wide")
    try control("exportClose").tap()
    XCUIDevice.shared.orientation = .portrait
    try control("materials").tap()
    capture(language + "-materials")
  }

  func testEnglishEditor() throws { try exercise("en") }
  func testArabicEditor() throws { try exercise("ar") }
}
