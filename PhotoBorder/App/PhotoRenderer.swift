import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PhotoError: LocalizedError {
    case unreadable, renderFailed, writeFailed, photosAccessDenied

    var errorDescription: String? {
        switch self {
        case .unreadable: return "This photo couldn’t be opened."
        case .renderFailed: return "The border couldn’t be added. The photo may be too large."
        case .writeFailed: return "The finished photo couldn’t be written."
        case .photosAccessDenied: return "Allow PhotoBorder to add photos in Settings, then try again."
        }
    }
}

/// Everything needed to produce one finished image.
struct RenderJob {
    struct Source {
        var url: URL
        /// Upright size, before cropping.
        var size: PixelSize
        var crop: Crop
    }

    var sources: [Source]
    var layout: FrameLayout
    var style: FrameStyle
    /// Width of the passport cutting guide; 0 for none.
    var edgeLine = 0.0
    var dpi: Int?
    var name: String
}

/// Decodes, draws and encodes photos. Call it off the main thread.
enum PhotoRenderer {
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let coreImage = CIContext(options: [.cacheIntermediates: false])

    // MARK: Reading

    static func uprightSize(_ url: URL) throws -> PixelSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw PhotoError.unreadable }
        // Orientations 5 to 8 are stored sideways.
        let isSideways = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return isSideways ? PixelSize(width: height, height: width) : PixelSize(width: width, height: height)
    }

    /// Decodes no more pixels than needed, with the EXIF orientation applied.
    static func decode(_ url: URL, longestEdge: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestEdge,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw PhotoError.unreadable }
        return image
    }

    static func apply(_ crop: Crop, to image: CGImage) throws -> CGImage {
        let rotated = try rotate(image, quarterTurns: crop.quarterTurns)
        guard crop.rect != Crop().rect else { return rotated }
        let width = Double(rotated.width), height = Double(rotated.height)
        let size = crop.size(of: PixelSize(width: image.width, height: image.height))
        let rect = CGRect(x: min((crop.rect.x * width).rounded(), width - Double(size.width)),
                          y: min((crop.rect.y * height).rounded(), height - Double(size.height)),
                          width: Double(size.width), height: Double(size.height))
        guard let cropped = rotated.cropping(to: rect) else { throw PhotoError.renderFailed }
        return cropped
    }

    static func rotate(_ image: CGImage, quarterTurns: Int) throws -> CGImage {
        guard quarterTurns % 4 != 0 else { return image }
        let sideways = quarterTurns % 2 != 0
        let context = try makeContext(width: sideways ? image.height : image.width,
                                      height: sideways ? image.width : image.height, matching: image)
        context.translateBy(x: CGFloat(context.width) / 2, y: CGFloat(context.height) / 2)
        // Core Graphics turns counterclockwise for positive angles.
        context.rotate(by: -CGFloat(quarterTurns) * .pi / 2)
        context.draw(image, in: CGRect(x: -CGFloat(image.width) / 2, y: -CGFloat(image.height) / 2,
                                       width: CGFloat(image.width), height: CGFloat(image.height)))
        return try finish(context)
    }

    static func colors(in image: CGImage) -> [RGBColor] {
        let side = 64
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                    bytesPerRow: side * 4, space: sRGB,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return Palette.colors(in: pixels)
    }

    // MARK: Writing

    /// Renders one job as a JPEG in `folder`.
    static func export(_ job: RenderJob, to folder: URL) throws -> URL {
        let image = try render(job)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let output = folder.appendingPathComponent("\(job.name).jpg")
        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, UTType.jpeg.identifier as CFString, 1, nil
        ) else { throw PhotoError.writeFailed }
        CGImageDestinationAddImage(destination, image, metadata(for: job) as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoError.writeFailed }
        return output
    }

    static func render(_ job: RenderJob) throws -> CGImage {
        let layout = job.layout
        var photos: [CGImage] = []
        for slot in layout.slots { photos.append(try photo(for: slot, in: job)) }
        let context = try makeContext(width: layout.canvas.width, height: layout.canvas.height, matching: photos.first)

        // Layouts count y from the top, Core Graphics from the bottom.
        func flipped(_ rect: PixelRect) -> CGRect {
            CGRect(x: rect.x, y: Double(layout.canvas.height) - rect.maxY, width: rect.width, height: rect.height)
        }
        context.setFillColor(cgColor(job.style.borderColor))
        context.fill(CGRect(x: 0, y: 0, width: layout.canvas.width, height: layout.canvas.height))
        for (slot, photo) in zip(layout.slots, photos) {
            context.draw(photo, in: flipped(slot.frame))
        }
        context.setFillColor(cgColor(job.style.outlineColor))
        for bar in layout.outlineRects(job.style) { context.fill(flipped(bar)) }
        if job.edgeLine > 0 {
            context.setFillColor(cgColor(.black))
            for bar in layout.edgeLineRects(job.edgeLine) { context.fill(flipped(bar)) }
        }
        return try finish(context)
    }

    /// The part of a photo that fills a slot, at the slot's exact size and sharpened if asked.
    private static func photo(for slot: FrameLayout.Slot, in job: RenderJob) throws -> CGImage {
        let source = job.sources[slot.photo]
        let share = slot.source.upperBound - slot.source.lowerBound
        let cropped = source.crop.size(of: source.size)
        let scale = min(1, max(slot.frame.width / share / Double(cropped.width),
                               slot.frame.height / Double(cropped.height)))
        let longest = Double(max(source.size.width, source.size.height))
        var image = try decode(source.url, longestEdge: max(1, Int((longest * scale).rounded(.up))))
        image = try apply(source.crop, to: image)

        let width = Int(slot.frame.width), height = Int(slot.frame.height)
        let isWhole = share == 1
        if !isWhole || image.width != width || image.height != height {
            let context = try makeContext(width: width, height: height, matching: image)
            // Drawing the whole photo and letting the edge clip it makes split halves meet exactly.
            let fullWidth = slot.frame.width / share
            context.draw(image, in: CGRect(x: -slot.source.lowerBound * fullWidth, y: 0,
                                           width: fullWidth, height: slot.frame.height))
            image = try finish(context)
        }
        return job.style.sharpening > 0 ? try sharpen(image, amount: job.style.sharpening) : image
    }

    private static func sharpen(_ image: CGImage, amount: Double) throws -> CGImage {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent()
            .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 1.0, kCIInputIntensityKey: amount])
            .cropped(to: input.extent)
        guard let result = coreImage.createCGImage(output, from: input.extent, format: .RGBA8,
                                                   colorSpace: outputSpace(of: image)) else {
            throw PhotoError.renderFailed
        }
        return result
    }

    // MARK: Helpers

    /// Keeps wide-gamut RGB photos in their own colour space; everything else becomes sRGB.
    private static func outputSpace(of image: CGImage?) -> CGColorSpace {
        guard let space = image?.colorSpace, space.model == .rgb, space.supportsOutput else { return sRGB }
        return space
    }

    /// Transparent areas stay transparent, so the border colour shows through them.
    private static func makeContext(width: Int, height: Int, matching image: CGImage?) throws -> CGContext {
        for space in [outputSpace(of: image), sRGB] {
            if let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                context.interpolationQuality = .high
                return context
            }
        }
        throw PhotoError.renderFailed
    }

    private static func finish(_ context: CGContext) throws -> CGImage {
        guard let image = context.makeImage() else { throw PhotoError.renderFailed }
        return image
    }

    private static func cgColor(_ color: RGBColor) -> CGColor {
        CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
    }

    /// Carries over capture date, camera and location. Size and orientation describe the new image.
    private static func metadata(for job: RenderJob) -> [CFString: Any] {
        var result: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: job.style.quality / 100,
            kCGImagePropertyOrientation: 1,
        ]
        var tiff: [CFString: Any] = [:]
        if let url = job.sources.first?.url,
           let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let original = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            if var exif = original[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                exif[kCGImagePropertyExifPixelXDimension] = job.layout.canvas.width
                exif[kCGImagePropertyExifPixelYDimension] = job.layout.canvas.height
                exif[kCGImagePropertyExifSubjectArea] = nil
                result[kCGImagePropertyExifDictionary] = exif
            }
            tiff = original[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            for key in [kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary] {
                result[key] = original[key]
            }
        }
        tiff[kCGImagePropertyTIFFOrientation] = 1
        if let dpi = job.dpi {
            result[kCGImagePropertyDPIWidth] = dpi
            result[kCGImagePropertyDPIHeight] = dpi
            tiff[kCGImagePropertyTIFFXResolution] = dpi
            tiff[kCGImagePropertyTIFFYResolution] = dpi
            tiff[kCGImagePropertyTIFFResolutionUnit] = 2
        }
        result[kCGImagePropertyTIFFDictionary] = tiff
        return result
    }
}
