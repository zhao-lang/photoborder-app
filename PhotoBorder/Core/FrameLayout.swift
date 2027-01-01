import Foundation

struct PixelSize: Equatable, Hashable {
    var width: Int
    var height: Int
    var aspect: Double { Double(width) / Double(height) }
}

struct PixelRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var maxX: Double { x + width }
    var maxY: Double { y + height }
}

/// Where everything goes on one finished image, in pixels from the top left.
/// Previews and exports both draw from this, so they always match.
struct FrameLayout: Equatable {
    struct Slot: Equatable {
        /// Which of the photos handed to the renderer goes here.
        var photo = 0
        /// Horizontal part of the photo that is shown: 0...1, or one half on split slides.
        var source: ClosedRange<Double> = 0...1
        var frame: PixelRect
    }

    /// The side where a split photo carries on into the neighbouring slide.
    enum Seam { case left, right }

    var canvas: PixelSize
    var slots: [Slot]
    var seam: Seam?

    /// Bounds an export bitmap to roughly 320 MB.
    static let maxPixels = 80_000_000.0

    // MARK: Border editor

    /// Returns nil while the custom ratio isn't valid.
    static func border(photo: PixelSize, settings: BorderSettings, maxPixels: Double = maxPixels) -> FrameLayout? {
        let ratio: Double
        if let passport = settings.passport {
            ratio = Double(passport.pixels.width) / Double(passport.pixels.height)
        } else if settings.ratio == .original {
            ratio = 0
        } else if let value = settings.ratio.value ?? AspectRatio.parse(settings.customRatio) {
            ratio = value
        } else {
            return nil
        }

        let width = Double(max(photo.width, 1)), height = Double(max(photo.height, 1))
        let share = min(max(settings.style.borderPercent, 0), 50) / 200
        var outerWidth = width + 2 * min(width, height) * share
        var outerHeight = height + 2 * min(width, height) * share
        if ratio > 0 {
            // The border is a share of the output's shorter side, so it looks the same on every photo in a set.
            let horizontal = share * min(1, 1 / ratio)
            outerWidth = max(width / (1 - 2 * horizontal), height * ratio / (1 - 2 * horizontal * ratio))
            outerHeight = outerWidth / ratio
        }
        let borderX = max(0, ((outerWidth.rounded() - width) / 2).rounded())
        let borderY = max(0, ((outerHeight.rounded() - height) / 2).rounded())
        let fullWidth = width + 2 * borderX, fullHeight = height + 2 * borderY

        if let passport = settings.passport {
            let size = PixelSize(width: passport.pixels.width, height: passport.pixels.height)
            let scale = min(Double(size.width) / fullWidth, Double(size.height) / fullHeight)
            return centered(width: width * scale, height: height * scale, on: size)
        }

        var scale = min(1, (maxPixels / (fullWidth * fullHeight)).squareRoot())
        if settings.resizeEnabled {
            scale = min(scale, Double(max(settings.maxEdge, 1)) / max(fullWidth, fullHeight))
        }
        let canvas = PixelSize(width: max(1, Int((fullWidth * scale).rounded())),
                               height: max(1, Int((fullHeight * scale).rounded())))
        return centered(width: width * scale, height: height * scale, on: canvas)
    }

    private static func centered(width: Double, height: Double, on canvas: PixelSize) -> FrameLayout {
        // Whole pixels keep edges crisp. Matching the canvas parity keeps opposite borders equal.
        func fit(_ length: Double, _ limit: Int) -> Double {
            var pixels = min(max(1, Int(length.rounded())), limit)
            if (limit - pixels) % 2 != 0, pixels > 1 { pixels -= 1 }
            return Double(pixels)
        }
        let w = fit(width, canvas.width), h = fit(height, canvas.height)
        let frame = PixelRect(x: ((Double(canvas.width) - w) / 2).rounded(.down),
                              y: ((Double(canvas.height) - h) / 2).rounded(.down), width: w, height: h)
        return FrameLayout(canvas: canvas, slots: [Slot(frame: frame)])
    }

    // MARK: Carousel

    private static func margin(_ settings: CarouselSettings) -> Double {
        let size = settings.slideSize
        return (settings.style.borderPercent / 200 * Double(min(size.width, size.height))).rounded()
    }

    static func single(photo: PixelSize, settings: CarouselSettings) -> FrameLayout {
        let canvas = PixelSize(width: settings.slideSize.width, height: settings.slideSize.height)
        let margin = margin(settings)
        let size = fitted(photo.aspect, Double(canvas.width) - 2 * margin, Double(canvas.height) - 2 * margin)
        return centered(width: size.width, height: size.height, on: canvas)
    }

    /// Two slides that show the photo as one picture while swiping.
    static func split(photo: PixelSize, settings: CarouselSettings) -> [FrameLayout] {
        let canvas = PixelSize(width: settings.slideSize.width, height: settings.slideSize.height)
        let width = Double(canvas.width), height = Double(canvas.height)
        let margin = margin(settings)
        let size = fitted(photo.aspect / 2, width - margin, height - 2 * margin)
        let y = ((height - size.height) / 2).rounded()
        return [
            FrameLayout(canvas: canvas, slots: [Slot(source: 0...0.5, frame: PixelRect(
                x: width - size.width, y: y, width: size.width, height: size.height))], seam: .right),
            FrameLayout(canvas: canvas, slots: [Slot(source: 0.5...1, frame: PixelRect(
                x: 0, y: y, width: size.width, height: size.height))], seam: .left),
        ]
    }

    /// Two photos on one slide, above each other or side by side, whichever shows them larger.
    static func stacked(_ first: PixelSize, _ second: PixelSize, settings: CarouselSettings) -> FrameLayout {
        let canvas = PixelSize(width: settings.slideSize.width, height: settings.slideSize.height)
        let gap = margin(settings)
        let innerWidth = Double(canvas.width) - 2 * gap, innerHeight = Double(canvas.height) - 2 * gap
        let rowHeight = ((innerHeight - gap) / 2).rounded(.down)
        let columnWidth = ((innerWidth - gap) / 2).rounded(.down)

        let rows = [first, second].map { fitted($0.aspect, innerWidth, rowHeight) }
        let columns = [first, second].map { fitted($0.aspect, columnWidth, innerHeight) }
        func area(_ sizes: [(width: Double, height: Double)]) -> Double {
            sizes.reduce(0) { $0 + $1.width * $1.height }
        }
        let vertical = area(rows) >= area(columns)
        let sizes = vertical ? rows : columns
        let length = vertical ? sizes[0].height + gap + sizes[1].height : sizes[0].width + gap + sizes[1].width
        var cursor = (((vertical ? Double(canvas.height) : Double(canvas.width)) - length) / 2).rounded(.down)

        var slots: [Slot] = []
        for (index, size) in sizes.enumerated() {
            let x = vertical ? ((Double(canvas.width) - size.width) / 2).rounded(.down) : cursor
            let y = vertical ? cursor : ((Double(canvas.height) - size.height) / 2).rounded(.down)
            slots.append(Slot(photo: index, frame: PixelRect(x: x, y: y, width: size.width, height: size.height)))
            cursor += (vertical ? size.height : size.width) + gap
        }
        return FrameLayout(canvas: canvas, slots: slots)
    }

    private static func fitted(_ aspect: Double, _ width: Double, _ height: Double) -> (width: Double, height: Double) {
        aspect > width / height
            ? (width, min(height, max(1, (width / aspect).rounded())))
            : (min(width, max(1, (height * aspect).rounded())), height)
    }

    // MARK: Outline

    /// Bars that surround each photo without covering it, limited to the border space there is.
    func outlineRects(_ style: FrameStyle) -> [PixelRect] {
        guard style.outlineEnabled else { return [] }
        let width = Double(canvas.width), height = Double(canvas.height)
        var line = style.outlinePoints * max(width, height) / 1000
        for slot in slots {
            let frame = slot.frame
            line = min(line, frame.y, height - frame.maxY)
            if seam != .left { line = min(line, frame.x) }
            if seam != .right { line = min(line, width - frame.maxX) }
        }
        if slots.count == 2 {
            let a = slots[0].frame, b = slots[1].frame
            line = min(line, max(b.x - a.maxX, b.y - a.maxY) / 2)
        }
        guard line > 0 else { return [] }

        return slots.flatMap { slot -> [PixelRect] in
            let frame = slot.frame
            let left = seam == .left ? 0 : line, right = seam == .right ? 0 : line
            let outerWidth = frame.width + left + right
            var bars = [
                PixelRect(x: frame.x - left, y: frame.y - line, width: outerWidth, height: line),
                PixelRect(x: frame.x - left, y: frame.maxY, width: outerWidth, height: line),
            ]
            if left > 0 { bars.append(PixelRect(x: frame.x - left, y: frame.y, width: left, height: frame.height)) }
            if right > 0 { bars.append(PixelRect(x: frame.maxX, y: frame.y, width: right, height: frame.height)) }
            return bars
        }
    }

    /// Cutting guide along the edge of a passport photo.
    func edgeLineRects(_ line: Double) -> [PixelRect] {
        let width = Double(canvas.width), height = Double(canvas.height)
        return [
            PixelRect(x: 0, y: 0, width: width, height: line),
            PixelRect(x: 0, y: height - line, width: width, height: line),
            PixelRect(x: 0, y: line, width: line, height: height - 2 * line),
            PixelRect(x: width - line, y: line, width: line, height: height - 2 * line),
        ]
    }
}
