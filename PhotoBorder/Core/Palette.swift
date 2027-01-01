import Foundation

enum Palette {
    /// Up to four main colours, plus a vivid accent when there is one that isn't already listed.
    /// `pixels` is packed 8-bit RGBA.
    static func colors(in pixels: [UInt8]) -> [RGBColor] {
        struct Bucket { var count = 0, red = 0, green = 0, blue = 0 }
        var buckets: [Int: Bucket] = [:]
        for i in stride(from: 0, to: pixels.count - 3, by: 4) where pixels[i + 3] > 127 {
            let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            let key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5)
            buckets[key, default: Bucket()].count += 1
            buckets[key]!.red += r
            buckets[key]!.green += g
            buckets[key]!.blue += b
        }
        let total = buckets.values.reduce(0) { $0 + $1.count }
        // The key breaks ties, so the same photo always gives the same colours.
        let ranked = buckets.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
            .map { _, bucket -> (color: RGBColor, count: Int) in
                let scale = 255 * Double(bucket.count)
                return (RGBColor(red: Double(bucket.red) / scale, green: Double(bucket.green) / scale,
                                 blue: Double(bucket.blue) / scale), bucket.count)
            }

        var result: [RGBColor] = []
        func isNew(_ color: RGBColor) -> Bool { result.allSatisfy { distance($0, color) > 0.2 } }
        for entry in ranked where result.count < 4 && isNew(entry.color) { result.append(entry.color) }
        let accent = ranked.filter { $0.count * 200 >= total && saturation($0.color) >= 0.3 }
            .max { saturation($0.color) < saturation($1.color) }
        if let accent, isNew(accent.color) { result.append(accent.color) }
        return result
    }

    private static func distance(_ a: RGBColor, _ b: RGBColor) -> Double {
        let (r, g, b) = (a.red - b.red, a.green - b.green, a.blue - b.blue)
        return (r * r + g * g + b * b).squareRoot()
    }

    /// Chroma rather than HSV saturation, so near-black never counts as vivid.
    private static func saturation(_ color: RGBColor) -> Double {
        let high = max(color.red, color.green, color.blue), low = min(color.red, color.green, color.blue)
        return high - low
    }
}
