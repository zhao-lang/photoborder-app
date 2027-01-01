import ImageIO
import XCTest
@testable import PhotoBorder

/// Exports real files and checks what is in them.
final class ExportTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("ExportTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private struct Output {
        let url: URL
        let image: CGImage
        let pixels: Bitmap
        let properties: [CFString: Any]
        func group(_ key: CFString) -> [CFString: Any] { properties[key] as? [CFString: Any] ?? [:] }
    }

    private func export(_ job: RenderJob) throws -> Output {
        let url = try PhotoRenderer.export(job, to: folder.appendingPathComponent(UUID().uuidString))
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return Output(url: url, image: image, pixels: Bitmap(image), properties: properties)
    }

    private func bordered(_ url: URL, crop: Crop = Crop(), edgeLine: Double = 0, dpi: Int? = nil,
                          _ change: (inout BorderSettings) -> Void = { _ in }) throws -> Output {
        var settings = BorderSettings()
        change(&settings)
        let size = try PhotoRenderer.uprightSize(url)
        let layout = try XCTUnwrap(FrameLayout.border(photo: crop.size(of: size), settings: settings))
        return try export(RenderJob(sources: [.init(url: url, size: size, crop: crop)], layout: layout,
                                    style: settings.style, edgeLine: edgeLine, dpi: dpi, name: "out"))
    }

    private func assertPixel(_ output: Output, _ x: Int, _ y: Int, _ expected: Pixel, _ note: String = "",
                             file: StaticString = #filePath, line: UInt = #line) {
        let actual = output.pixels[x, y]
        XCTAssertTrue(actual.isClose(to: expected), "\(note) at \(x),\(y): \(actual), expected \(expected)",
                      file: file, line: line)
    }

    // MARK: Orientation, crop and colour

    func testEveryOrientationExportsUpright() throws {
        for orientation in [1, 3, 6, 8] {
            let url = try TestImages.quarters(orientation: orientation, to: folder, name: "o\(orientation)")
            let out = try bordered(url) { $0.ratio = .original }
            // 10% of the shorter side, half on each side: 10 px.
            XCTAssertEqual([out.pixels.width, out.pixels.height], [420, 220], "orientation \(orientation)")
            let note = "orientation \(orientation)"
            assertPixel(out, 110, 60, .red, note)
            assertPixel(out, 310, 60, .green, note)
            assertPixel(out, 110, 160, .blue, note)
            assertPixel(out, 310, 160, .yellow, note)
            for (x, y) in [(2, 2), (417, 2), (2, 217), (417, 217), (2, 110), (210, 2)] {
                assertPixel(out, x, y, .white, note)
            }
            XCTAssertEqual(out.properties[kCGImagePropertyOrientation] as? Int ?? 1, 1)
        }
    }

    func testCropKeepsTheChosenPart() throws {
        let url = try TestImages.quarters(orientation: 6, to: folder)
        let crop = Crop(rect: PixelRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
        let out = try bordered(url, crop: crop) { $0.ratio = .original; $0.style.borderPercent = 0 }
        XCTAssertEqual([out.pixels.width, out.pixels.height], [200, 100])
        for (x, y) in [(12, 12), (187, 12), (12, 87), (187, 87)] { assertPixel(out, x, y, .green) }
    }

    func testRotationTurnsClockwise() throws {
        let url = try TestImages.quarters(to: folder)
        let out = try bordered(url, crop: Crop().rotated()) { $0.ratio = .original; $0.style.borderPercent = 0 }
        XCTAssertEqual([out.pixels.width, out.pixels.height], [200, 400])
        assertPixel(out, 50, 100, .blue)
        assertPixel(out, 150, 100, .red)
        assertPixel(out, 50, 300, .yellow)
        assertPixel(out, 150, 300, .green)
    }

    func testBorderAndOutlineColors() throws {
        let url = try TestImages.quarters(to: folder)
        let out = try bordered(url) {
            $0.ratio = .original
            $0.style.borderPercent = 40  // 40 px on each side
            $0.style.borderColor = .gray
            $0.style.outlineEnabled = true
            $0.style.outlinePoints = 25  // 12 px on a 480 px canvas
        }
        XCTAssertEqual([out.pixels.width, out.pixels.height], [480, 280])
        assertPixel(out, 10, 140, Pixel(r: 128, g: 128, b: 128), "border")
        assertPixel(out, 34, 100, .black, "left outline")
        assertPixel(out, 240, 246, .black, "bottom outline")
        assertPixel(out, 60, 100, .red, "photo")
    }

    func testWideGamutPhotosStayWideGamut() throws {
        let url = try TestImages.write(width: 60, height: 60, to: folder, space: CGColorSpace.displayP3) { _, _ in
            Pixel(r: 250, g: 20, b: 20)
        }
        let space = try XCTUnwrap(try bordered(url).image.colorSpace)
        XCTAssertTrue(space.isWideGamutRGB)
    }

    func testBorderColorShowsThroughTransparency() throws {
        let url = try TestImages.write(width: 200, height: 100, to: folder, type: .png) { x, _ in
            x < 100 ? .clear : .red
        }
        let out = try bordered(url) { $0.ratio = .original; $0.style.borderColor = RGBColor(red: 0, green: 0, blue: 1) }
        assertPixel(out, 50, 55, Pixel(r: 0, g: 0, b: 255))
        assertPixel(out, 160, 55, .red)
    }

    // MARK: Size, quality and sharpening

    func testResize() throws {
        let url = try TestImages.quarters(to: folder)
        let out = try bordered(url) { $0.resizeEnabled = true; $0.maxEdge = 150 }
        XCTAssertEqual([out.pixels.width, out.pixels.height], [150, 150])
        assertPixel(out, 40, 58, .red)
        assertPixel(out, 110, 92, .yellow)
    }

    func testQualityChangesFileSize() throws {
        let url = try TestImages.write(width: 300, height: 300, to: folder) { x, y in
            let value = (x * 73 + y * 151 + x * y * 7) % 256
            return Pixel(r: value, g: value, b: value)
        }
        func bytes(_ quality: Double) throws -> Int {
            try Data(contentsOf: bordered(url) { $0.style.quality = quality }.url).count
        }
        XCTAssertLessThan(try bytes(60), try bytes(99))
    }

    func testSharpeningStrengthensEdgesButNotTheBorder() throws {
        let url = try TestImages.write(width: 200, height: 200, to: folder) { x, _ in
            let value = x < 100 ? 100 : 150
            return Pixel(r: value, g: value, b: value)
        }
        func contrast(_ amount: Double) throws -> Int {
            let out = try bordered(url) { $0.ratio = .original; $0.style.sharpening = amount; $0.style.quality = 100 }
            assertPixel(out, 3, 100, .white, "border")
            let row = (100...120).map { out.pixels[$0, 100].r }
            return row.max()! - row.min()!
        }
        XCTAssertGreaterThan(try contrast(3.5), try contrast(0) + 15)
    }

    // MARK: Metadata and passport

    func testPhotoDetailsAreKept() throws {
        let url = try TestImages.quarters(orientation: 6, to: folder, properties: [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:05:06 07:08:09"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "TestCam"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.5, kCGImagePropertyGPSLatitudeRef: "N"],
        ])
        let out = try bordered(url)
        let exif = out.group(kCGImagePropertyExifDictionary)
        XCTAssertEqual(exif[kCGImagePropertyExifDateTimeOriginal] as? String, "2024:05:06 07:08:09")
        XCTAssertEqual(exif[kCGImagePropertyExifPixelXDimension] as? Int, out.pixels.width)
        XCTAssertEqual(out.group(kCGImagePropertyTIFFDictionary)[kCGImagePropertyTIFFMake] as? String, "TestCam")
        let latitude = out.group(kCGImagePropertyGPSDictionary)[kCGImagePropertyGPSLatitude] as? Double
        XCTAssertEqual(try XCTUnwrap(latitude), 37.5, accuracy: 0.001)
        // A leftover sideways tag would make other apps turn the photo again.
        XCTAssertEqual(out.group(kCGImagePropertyTIFFDictionary)[kCGImagePropertyTIFFOrientation] as? Int ?? 1, 1)
    }

    func testPassportPhoto() throws {
        let url = try TestImages.quarters(to: folder)
        let out = try bordered(url, edgeLine: PassportSize.edgeLinePixels, dpi: PassportSize.dpi) {
            $0 = .passport(.metric35x45)
        }
        XCTAssertEqual([out.pixels.width, out.pixels.height], [413, 531])
        XCTAssertEqual(out.properties[kCGImagePropertyDPIWidth] as? Int, 300)
        XCTAssertLessThan(out.pixels[0, 20].r, 60, "cutting line")
        assertPixel(out, 200, 40, .white)
    }

    // MARK: Carousel

    func testSplitSlidesJoinWithoutAGap() throws {
        let url = try TestImages.write(width: 800, height: 400, to: folder) { x, _ in
            Pixel(r: 40 + x / 5, g: 60, b: 200 - x / 5)
        }
        let size = try PhotoRenderer.uprightSize(url)
        let settings = CarouselSettings()
        let slides = try FrameLayout.split(photo: size, settings: settings).map { layout in
            try export(RenderJob(sources: [.init(url: url, size: size, crop: Crop())], layout: layout,
                                 style: settings.style, name: "slide"))
        }
        XCTAssertEqual([slides[0].pixels.width, slides[0].pixels.height], [1440, 1920])
        let middle = Pixel(r: 120, g: 60, b: 120)
        assertPixel(slides[0], 1439, 960, middle, "left of the seam")
        assertPixel(slides[1], 0, 960, middle, "right of the seam")
        assertPixel(slides[0], 10, 960, .white, "outer border")
        assertPixel(slides[1], 1429, 960, .white, "outer border")
        assertPixel(slides[0], 80, 960, Pixel(r: 40, g: 60, b: 200), "start of the photo")
    }

    func testStackedPhotosKeepTheirOrder() throws {
        let red = try TestImages.write(width: 300, height: 200, to: folder, name: "a") { _, _ in .red }
        let blue = try TestImages.write(width: 300, height: 200, to: folder, name: "b") { _, _ in .blue }
        let size = PixelSize(width: 300, height: 200)
        let layout = FrameLayout.stacked(size, size, settings: CarouselSettings())
        let out = try export(RenderJob(sources: [red, blue].map { .init(url: $0, size: size, crop: Crop()) },
                                       layout: layout, style: FrameStyle(), name: "stack"))
        for (slot, color) in zip(layout.slots, [Pixel.red, .blue]) {
            let frame = slot.frame
            assertPixel(out, Int(frame.x + frame.width / 2), Int(frame.y + frame.height / 2), color)
        }
    }

    // MARK: Opening and sharing

    func testAppDeclaresItsPrivacyPractices() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try XCTUnwrap(NSDictionary(contentsOf: url))
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((manifest["NSPrivacyAccessedAPITypes"] as? [Any])?.count, 1)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool, false)
    }

    func testUnreadableFileFails() throws {
        let url = folder.appendingPathComponent("broken.jpg")
        try Data("not a photo".utf8).write(to: url)
        XCTAssertThrowsError(try PhotoRenderer.uprightSize(url))
    }

    @MainActor
    func testWorkspaceLoadsAndSharesPhotos() async throws {
        let first = try TestImages.quarters(to: folder.appendingPathComponent("1"), name: "same")
        let second = try TestImages.quarters(orientation: 6, to: folder.appendingPathComponent("2"), name: "same")
        let broken = folder.appendingPathComponent("broken.jpg")
        try Data("not a photo".utf8).write(to: broken)

        let workspace = Workspace()
        let added = await workspace.load([first, broken, second])
        XCTAssertEqual(workspace.photos.map(\.id), added)
        XCTAssertEqual(workspace.photos.map(\.size), Array(repeating: PixelSize(width: 400, height: 200), count: 2))
        XCTAssertEqual(workspace.message, "1 of 3 photos couldn’t be opened.")
        XCTAssertFalse(workspace.isBusy)

        workspace.setCrop(Crop().rotated(), for: added[0])
        XCTAssertEqual(workspace.photos[0].croppedSize, PixelSize(width: 200, height: 400))
        XCTAssertEqual(workspace.photos[0].display.height, 400)

        let settings = BorderSettings()
        await workspace.share(workspace.photos.map { photo in
            RenderJob(sources: [photo.source],
                      layout: FrameLayout.border(photo: photo.croppedSize, settings: settings)!,
                      style: settings.style, name: "\(photo.name)-border")
        })
        let urls = try XCTUnwrap(workspace.shared).urls
        XCTAssertEqual(urls.map(\.lastPathComponent), ["same-border.jpg", "same-border.jpg"])
        XCTAssertEqual(Set(urls).count, 2)
        for url in urls { XCTAssertTrue(FileManager.default.fileExists(atPath: url.path)) }

        workspace.remove(added)
        XCTAssertTrue(workspace.photos.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.path), "the original must not be deleted")
    }
}
