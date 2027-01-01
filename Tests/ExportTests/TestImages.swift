import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PhotoBorder

struct Pixel: Equatable {
    var r: Int, g: Int, b: Int, a = 255

    static let red = Pixel(r: 220, g: 30, b: 30), green = Pixel(r: 30, g: 180, b: 30)
    static let blue = Pixel(r: 30, g: 30, b: 220), yellow = Pixel(r: 230, g: 220, b: 30)
    static let white = Pixel(r: 255, g: 255, b: 255), black = Pixel(r: 0, g: 0, b: 0)
    static let clear = Pixel(r: 0, g: 0, b: 0, a: 0)

    func isClose(to other: Pixel, tolerance: Int = 12) -> Bool {
        abs(r - other.r) <= tolerance && abs(g - other.g) <= tolerance && abs(b - other.b) <= tolerance
    }
}

/// Pixels of an image as sRGB, addressed from the top left.
struct Bitmap {
    let width: Int
    let height: Int
    private var bytes: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let (w, h) = (width, height)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    subscript(x: Int, y: Int) -> Pixel {
        let i = (y * width + x) * 4
        return Pixel(r: Int(bytes[i]), g: Int(bytes[i + 1]), b: Int(bytes[i + 2]), a: Int(bytes[i + 3]))
    }
}

/// Builds source files pixel by pixel, so the tests don't rely on the code they check.
enum TestImages {
    static func write(width: Int, height: Int, to folder: URL, name: String = "photo", type: UTType = .jpeg,
                      space: CFString = CGColorSpace.sRGB, properties: [CFString: Any] = [:],
                      pixel: (Int, Int) -> Pixel) throws -> URL {
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let p = pixel(x, y)
                bytes += [UInt8(p.r), UInt8(p.g), UInt8(p.b), UInt8(p.a)]
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
        let image = try XCTUnwrap(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: space)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name).appendingPathExtension(for: type)
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            url as CFURL, type.identifier as CFString, 1, nil))
        var all = properties
        all[kCGImageDestinationLossyCompressionQuality] = 1.0
        CGImageDestinationAddImage(destination, image, all as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    /// Looks 400 × 200 with red, green, blue and yellow quarters once the EXIF orientation is applied.
    static func quarters(orientation: Int = 1, to folder: URL, name: String = "photo",
                         properties: [CFString: Any] = [:]) throws -> URL {
        let width = 400, height = 200
        func upright(_ x: Int, _ y: Int) -> Pixel {
            y < height / 2 ? (x < width / 2 ? .red : .green) : (x < width / 2 ? .blue : .yellow)
        }
        var properties = properties
        properties[kCGImagePropertyOrientation] = orientation
        let sideways = orientation >= 5
        return try write(width: sideways ? height : width, height: sideways ? width : height, to: folder,
                         name: name, properties: properties) { x, y in
            switch orientation {
            case 3: return upright(width - 1 - x, height - 1 - y)
            case 6: return upright(width - 1 - y, x)
            case 8: return upright(y, height - 1 - x)
            default: return upright(x, y)
            }
        }
    }
}
