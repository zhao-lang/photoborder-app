import XCTest
#if canImport(BorderCore)
@testable import BorderCore  // swift test
#else
@testable import PhotoBorder  // Xcode
#endif

final class CoreTests: XCTestCase {
    private let landscape = PixelSize(width: 1200, height: 800)
    private let shapes = [PixelSize(width: 4000, height: 3000), PixelSize(width: 3000, height: 4000),
                          PixelSize(width: 1003, height: 777), PixelSize(width: 4500, height: 1000)]

    private func layout(_ photo: PixelSize, _ change: (inout BorderSettings) -> Void = { _ in }) -> FrameLayout {
        var settings = BorderSettings()
        change(&settings)
        return FrameLayout.border(photo: photo, settings: settings)!
    }

    func testDefaultsGiveASquareWithFivePercentPerSide() {
        // 10% covers both sides together: 1200 / 0.9, rounded up to whole pixels on each side.
        XCTAssertEqual(layout(landscape).canvas, PixelSize(width: 1334, height: 1334))
        XCTAssertEqual(layout(landscape).slots[0].frame, PixelRect(x: 67, y: 267, width: 1200, height: 800))
    }

    func testOriginalRatioHasEvenBorder() {
        let l = layout(landscape) { $0.ratio = .original }
        XCTAssertEqual(l.canvas, PixelSize(width: 1280, height: 880))
        XCTAssertEqual(l.slots[0].frame.x, 40)
        XCTAssertEqual(l.slots[0].frame.y, 40)
    }

    func testRatiosKeepShapeAndMinimumBorder() {
        for photo in shapes {
            for ratio in AspectRatio.allCases {
                guard let value = ratio.value else { continue }
                for percent in [0.0, 10, 50] {
                    let l = layout(photo) { $0.ratio = ratio; $0.style.borderPercent = percent }
                    let f = l.slots[0].frame
                    XCTAssertEqual(l.canvas.aspect, value, accuracy: 0.005)
                    let short = Double(min(l.canvas.width, l.canvas.height))
                    XCTAssertEqual(min(f.x, f.y), short * percent / 200, accuracy: 1.5)
                    XCTAssertEqual(f.x * 2 + f.width, Double(l.canvas.width))
                    XCTAssertEqual(f.y * 2 + f.height, Double(l.canvas.height))
                }
            }
        }
    }

    func testCustomRatio() {
        XCTAssertEqual(AspectRatio.parse(" 65 : 24")!, 65.0 / 24, accuracy: 1e-9)
        for bad in ["", "65", "0:1", "1:-2", "a:b", "1:2:3", "1000:1"] { XCTAssertNil(AspectRatio.parse(bad), bad) }
        var settings = BorderSettings(ratio: .custom, customRatio: "nope")
        XCTAssertNil(FrameLayout.border(photo: landscape, settings: settings))
        settings.customRatio = "2:1"
        XCTAssertEqual(FrameLayout.border(photo: landscape, settings: settings)!.canvas.aspect, 2, accuracy: 0.01)
    }

    func testResizeLimitsLongestEdgeButNeverEnlarges() {
        let big = layout(shapes[0]) { $0.resizeEnabled = true; $0.maxEdge = 1440 }
        XCTAssertEqual(big.canvas, PixelSize(width: 1440, height: 1440))
        let small = layout(landscape) { $0.resizeEnabled = true; $0.maxEdge = 5000 }
        XCTAssertEqual(small.canvas.width, 1334)
    }

    func testHugeCanvasIsCapped() {
        let l = layout(PixelSize(width: 16000, height: 4000)) { $0.ratio = .r9x16 }
        XCTAssertLessThan(Double(l.canvas.width * l.canvas.height), 80_100_000)
    }

    func testPassportSizes() {
        for size in PassportSize.allCases {
            for photo in shapes {
                let l = FrameLayout.border(photo: photo, settings: .passport(size))!
                XCTAssertEqual(l.canvas, PixelSize(width: size.pixels.width, height: size.pixels.height))
                XCTAssertGreaterThanOrEqual(min(l.slots[0].frame.x, l.slots[0].frame.y), 0)
            }
        }
    }

    func testOutlineScalesAndStaysInsideBorder() {
        let l = layout(landscape)
        var style = FrameStyle(outlineEnabled: true)
        XCTAssertEqual(l.outlineRects(style)[0].height, 2.668, accuracy: 0.001)
        style.outlinePoints = 50
        for bar in l.outlineRects(style) {
            XCTAssertGreaterThanOrEqual(bar.x, 0)
            XCTAssertLessThanOrEqual(bar.maxX, Double(l.canvas.width))
        }
        XCTAssertTrue(layout(landscape) { $0.style.borderPercent = 0 }.outlineRects(style).isEmpty)
        XCTAssertTrue(l.outlineRects(FrameStyle()).isEmpty)
    }

    func testCarouselSlideSizes() {
        func size(_ ratio: AspectRatio, _ recommended: Bool = true) -> [Int] {
            let s = CarouselSettings(ratio: ratio, usesRecommendedSize: recommended).slideSize
            return [s.width, s.height]
        }
        XCTAssertEqual(size(.r3x4), [1440, 1920])
        XCTAssertEqual(size(.r1x1), [1440, 1440])
        XCTAssertEqual(size(.r4x3), [1920, 1440])
        XCTAssertEqual(size(.r16x9), [2160, 1215])
        XCTAssertEqual(size(.r1x1, false), [2048, 2048])
        XCTAssertEqual(size(.r9x16, false), [1152, 2048])
    }

    func testSplitHalvesMeetAtTheSeam() {
        let slides = FrameLayout.split(photo: PixelSize(width: 6000, height: 2000), settings: CarouselSettings())
        let left = slides[0].slots[0], right = slides[1].slots[0]
        XCTAssertEqual(left.frame.maxX, 1440)
        XCTAssertEqual(right.frame.x, 0)
        XCTAssertEqual(left.frame.y, right.frame.y)
        XCTAssertEqual(left.source.upperBound, right.source.lowerBound)
        // No outline may cross the seam.
        let style = FrameStyle(outlineEnabled: true)
        XCTAssertEqual(slides[0].outlineRects(style).map(\.maxX).max(), 1440)
        XCTAssertEqual(slides[1].outlineRects(style).map(\.x).min(), 0)
        XCTAssertEqual(slides[0].outlineRects(style).count, 3)
    }

    func testCarouselPhotosStayInsideAndKeepProportions() {
        for ratio in AspectRatio.carousel {
            for percent in [0.0, 10, 50] {
                let settings = CarouselSettings(style: FrameStyle(borderPercent: percent), ratio: ratio)
                for a in shapes {
                    for b in shapes {
                        let l = FrameLayout.stacked(a, b, settings: settings)
                        for (slot, photo) in zip(l.slots, [a, b]) {
                            XCTAssertGreaterThanOrEqual(min(slot.frame.x, slot.frame.y), 0)
                            XCTAssertLessThanOrEqual(slot.frame.maxX, Double(l.canvas.width))
                            XCTAssertLessThanOrEqual(slot.frame.maxY, Double(l.canvas.height))
                            XCTAssertEqual(slot.frame.width / slot.frame.height / photo.aspect, 1, accuracy: 0.02)
                        }
                        let (f, s) = (l.slots[0].frame, l.slots[1].frame)
                        XCTAssertTrue(f.maxX <= s.x || f.maxY <= s.y, "photos overlap")
                    }
                }
            }
        }
        // Two landscapes on a portrait slide go above each other.
        let l = FrameLayout.stacked(landscape, landscape, settings: CarouselSettings())
        XCTAssertGreaterThan(l.slots[1].frame.y, l.slots[0].frame.maxY)
    }

    func testCarouselEditing() {
        let photos = [UUID(), UUID(), UUID()]
        var items = photos.map { CarouselItem(content: .single($0)) }
        items.stack(at: 0)
        XCTAssertEqual(items.map(\.photoIDs), [[photos[0], photos[1]], [photos[2]]])
        XCTAssertFalse(items.canStack(at: 0))
        items.unstack(at: 0)
        XCTAssertEqual(items.flatMap(\.photoIDs), photos)
        items.toggleSplit(at: 1)
        XCTAssertEqual(items.map(\.slideCount), [1, 2, 1])
        XCTAssertFalse(items.canStack(at: 0))
        items.toggleSplit(at: 1)
        XCTAssertTrue(items.canStack(at: 1))
        XCTAssertFalse(items.canStack(at: 2))
    }

    func testCropRotation() {
        let crop = Crop(rect: PixelRect(x: 0, y: 0, width: 0.5, height: 0.25))
        // The top left moves to the top right on a clockwise turn.
        XCTAssertEqual(crop.rotated().rect, PixelRect(x: 0.75, y: 0, width: 0.25, height: 0.5))
        XCTAssertEqual(crop.rotated().rotated().rotated().rotated(), crop)
        XCTAssertEqual(crop.size(of: landscape), PixelSize(width: 600, height: 200))
        XCTAssertEqual(crop.rotated().size(of: landscape), PixelSize(width: 200, height: 600))
    }

    func testCropResizeKeepsRatioAndBounds() {
        let start = Crop.centeredRect(ratio: 1, in: landscape)
        XCTAssertEqual(start.width * 1200, start.height * 800, accuracy: 1e-6)
        for corner in Crop.Corner.allCases {
            for (dx, dy) in [(-2.0, -2.0), (2.0, 2.0), (0.1, -0.2), (-0.1, 0.05)] {
                let rect = Crop.resized(start, corner: corner, dx: dx, dy: dy, ratio: 1, in: landscape)
                XCTAssertEqual(rect.width * 1200, rect.height * 800, accuracy: 1e-6)
                XCTAssertGreaterThanOrEqual(min(rect.x, rect.y), -1e-9)
                XCTAssertLessThanOrEqual(max(rect.maxX, rect.maxY), 1 + 1e-9)
                XCTAssertGreaterThan(rect.width, 0)
            }
        }
        XCTAssertEqual(Crop.moved(start, dx: 5, dy: 5).maxX, 1, accuracy: 1e-9)
    }

    func testPalette() {
        let blue: [UInt8] = [40, 110, 170, 255], red: [UInt8] = [230, 20, 20, 255]
        let pixels = Array(repeating: blue, count: 900).flatMap { $0 } + Array(repeating: red, count: 100).flatMap { $0 }
        let colors = Palette.colors(in: pixels)
        XCTAssertEqual(colors.count, 2)
        XCTAssertEqual(colors[0].blue * 255, 170, accuracy: 0.01)
        XCTAssertTrue(Palette.colors(in: []).isEmpty)
    }
}
