import XCTest

/// Walks through the main paths with two generated 1200 × 800 photos.
final class ScreenTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(samples: Bool = true) {
        app.launchArguments = samples ? ["-samplePhotos"] : []
        app.launch()
    }

    private func assertAppears(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(element) didn’t appear", file: file, line: line)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testEmptyStateOffersPhotos() {
        launch(samples: false)
        assertAppears(app.buttons["Choose Photos"])
        capture("empty")
        app.buttons["Privacy Policy"].tap()
        assertAppears(app.navigationBars["Privacy Policy"])
        assertAppears(app.staticTexts["No data collection"])
        capture("privacy")
    }

    func testBorderAndShapeChangeTheOutput() {
        launch()
        assertAppears(app.staticTexts["1334 × 1334 px"])
        capture("border")
        app.buttons["Original"].tap()
        assertAppears(app.staticTexts["1280 × 880 px"])
        app.sliders["Border"].adjust(toNormalizedSliderPosition: 0)
        assertAppears(app.staticTexts["1200 × 800 px"])
    }

    func testCropAndRotate() throws {
        launch()
        assertAppears(app.staticTexts["1334 × 1334 px"])
        app.buttons["Original"].tap()
        app.buttons["Crop"].tap()
        assertAppears(app.navigationBars["Crop"])
        app.buttons["Rotate"].tap()
        assertAppears(app.staticTexts["800 × 1200 px"])
        // The editor behind the crop screen has a 1:1 button too.
        let square = app.buttons.matching(identifier: "1:1").allElementsBoundByIndex.first { $0.isHittable }
        try XCTUnwrap(square).tap()
        assertAppears(app.staticTexts["800 × 800 px"])
        capture("crop")
        app.buttons["Apply"].tap()
        // 800 px plus 5% on each side.
        assertAppears(app.staticTexts["880 × 880 px"])
        capture("cropped")
    }

    func testAdvancedControlsOpen() {
        launch()
        assertAppears(app.staticTexts["1334 × 1334 px"])
        let advanced = app.staticTexts["Color, outline, quality, sharpening"]
        assertAppears(advanced)
        advanced.tap()
        assertAppears(app.staticTexts["From this photo"])
        app.swipeUp()
        capture("advanced")
    }

    func testCarouselSplitAndStack() {
        launch()
        app.tabBars.buttons["Carousel"].tap()
        assertAppears(app.navigationBars["Carousel · 2"])
        capture("carousel")
        app.buttons["Split"].tap()
        assertAppears(app.navigationBars["Carousel · 3"])
        capture("carousel-split")
        app.buttons["Join"].tap()
        assertAppears(app.navigationBars["Carousel · 2"])
        app.buttons["Stack"].tap()
        assertAppears(app.navigationBars["Carousel · 1"])
        capture("carousel-stacked")
        app.buttons["Unstack"].tap()
        assertAppears(app.navigationBars["Carousel · 2"])
    }
}
