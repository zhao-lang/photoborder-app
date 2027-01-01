import Foundation

enum AspectRatio: String, CaseIterable, Identifiable, Codable {
    case original = "Original"
    case r1x1 = "1:1", r2x3 = "2:3", r3x4 = "3:4", r4x5 = "4:5", r9x16 = "9:16"
    case r3x2 = "3:2", r4x3 = "4:3", r16x9 = "16:9"
    case custom = "Custom"

    static let carousel: [AspectRatio] = [.r9x16, .r4x5, .r3x4, .r1x1, .r4x3, .r3x2, .r16x9]

    var id: String { rawValue }

    /// Width divided by height; nil for `original` and `custom`.
    var value: Double? { Self.parse(rawValue) }

    /// Longest edge that suits social media posts of this shape.
    var recommendedPixels: Int? {
        switch self {
        case .r16x9: return 2160
        case .r4x3, .r3x4, .r9x16: return 1920
        case .r1x1: return 1440
        case .r4x5: return 1800
        default: return nil
        }
    }

    /// Reads "65:24". Extreme shapes are rejected because they leave no usable picture.
    static func parse(_ text: String) -> Double? {
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
            .map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 2, let width = parts[0], let height = parts[1], width > 0, height > 0 else { return nil }
        let ratio = width / height
        return (0.05...20).contains(ratio) ? ratio : nil
    }
}

struct RGBColor: Hashable, Codable {
    var red: Double
    var green: Double
    var blue: Double

    static let white = RGBColor(red: 1, green: 1, blue: 1)
    static let black = RGBColor(red: 0, green: 0, blue: 0)
    static let lightGray = RGBColor(red: 229 / 255, green: 229 / 255, blue: 229 / 255)
    static let gray = RGBColor(red: 128 / 255, green: 128 / 255, blue: 128 / 255)
}

/// Settings shared by the border editor and the carousel maker.
struct FrameStyle: Equatable, Codable {
    static let borderRange = 0.0...50.0
    static let outlineRange = 1.0...50.0
    static let qualityRange = 60.0...100.0
    static let sharpeningRange = 0.0...10.0

    /// Both borders together, as a percentage of the output's shorter side: 10 leaves 5% on each side.
    var borderPercent = 10.0
    var borderColor = RGBColor.white
    var outlineEnabled = false
    var outlineColor = RGBColor.black
    /// Thousandths of the output's longest edge.
    var outlinePoints = 2.0
    var quality = 92.0
    var sharpening = 0.0
}

enum PassportSize: String, CaseIterable, Identifiable, Codable {
    case us2x2, metric35x45

    static let dpi = 300
    static let edgeLinePixels = 2.0

    var id: String { rawValue }
    var label: String { self == .us2x2 ? "2 × 2 in" : "35 × 45 mm" }
    var pixels: (width: Int, height: Int) { self == .us2x2 ? (600, 600) : (413, 531) }
}

struct BorderSettings: Equatable, Codable {
    var style = FrameStyle()
    var ratio = AspectRatio.r1x1
    var customRatio = ""
    var resizeEnabled = false
    var maxEdge = 2048
    /// Overrides the shape and the size when set.
    var passport: PassportSize?
    var passportEdgeLine = true

    static let whiteBorder = BorderSettings()
    static let blackBorder = BorderSettings(style: FrameStyle(borderPercent: 8, borderColor: .black), ratio: .original)
    static let squarePost = BorderSettings(style: FrameStyle(borderPercent: 6))
    static func passport(_ size: PassportSize) -> BorderSettings {
        BorderSettings(style: FrameStyle(borderPercent: 0), passport: size)
    }
}

struct CarouselSettings: Equatable, Codable {
    var style = FrameStyle(sharpening: 0.5)
    var ratio = AspectRatio.r3x4
    var usesRecommendedSize = true
    var maxEdge = 2048

    var slideSize: (width: Int, height: Int) {
        let ratio = ratio.value ?? 0.75
        let width: Double, height: Double
        if !usesRecommendedSize {
            let edge = Double(max(maxEdge, 1))
            (width, height) = ratio >= 1 ? (edge, edge / ratio) : (edge * ratio, edge)
        } else if ratio >= 1.5 {
            (width, height) = (2160, 2160 / ratio)
        } else if ratio > 1 {
            (width, height) = (1440 * ratio, 1440)
        } else {
            (width, height) = (1440, 1440 / ratio)
        }
        return (max(1, Int(width.rounded())), max(1, Int(height.rounded())))
    }
}
