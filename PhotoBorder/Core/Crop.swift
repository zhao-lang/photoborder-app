import Foundation

/// A rotation in quarter turns, then a crop given as fractions of the rotated photo.
struct Crop: Equatable {
    var quarterTurns = 0
    var rect = PixelRect(x: 0, y: 0, width: 1, height: 1)

    func rotatedSize(of photo: PixelSize) -> PixelSize {
        quarterTurns % 2 == 0 ? photo : PixelSize(width: photo.height, height: photo.width)
    }

    func size(of photo: PixelSize) -> PixelSize {
        let rotated = rotatedSize(of: photo)
        return PixelSize(width: max(1, Int((Double(rotated.width) * rect.width).rounded())),
                         height: max(1, Int((Double(rotated.height) * rect.height).rounded())))
    }

    /// Turns the photo clockwise. The same part of the picture stays selected.
    func rotated() -> Crop {
        Crop(quarterTurns: (quarterTurns + 1) % 4,
             rect: PixelRect(x: max(0, 1 - rect.maxY), y: rect.x, width: rect.height, height: rect.width))
    }

    // MARK: Editing. `size` is the rotated photo; ratios are in its pixels.

    enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
        var isLeft: Bool { self == .topLeft || self == .bottomLeft }
        var isTop: Bool { self == .topLeft || self == .topRight }
    }

    /// Largest centred crop with the given shape.
    static func centeredRect(ratio: Double, in size: PixelSize) -> PixelRect {
        let relative = ratio / size.aspect
        let width = min(1, relative), height = min(1, 1 / relative)
        return PixelRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height)
    }

    static func moved(_ rect: PixelRect, dx: Double, dy: Double) -> PixelRect {
        var result = rect
        result.x = min(max(rect.x + dx, 0), 1 - rect.width)
        result.y = min(max(rect.y + dy, 0), 1 - rect.height)
        return result
    }

    /// Drags one corner while the opposite one stays put.
    static func resized(_ rect: PixelRect, corner: Corner, dx: Double, dy: Double,
                        ratio: Double?, in size: PixelSize) -> PixelRect {
        let anchorX = corner.isLeft ? rect.maxX : rect.x
        let anchorY = corner.isTop ? rect.maxY : rect.y
        let maxWidth = corner.isLeft ? anchorX : 1 - anchorX
        let maxHeight = corner.isTop ? anchorY : 1 - anchorY
        var width = min(max(rect.width + (corner.isLeft ? -dx : dx), 0.05), maxWidth)
        var height = min(max(rect.height + (corner.isTop ? -dy : dy), 0.05), maxHeight)
        if let ratio {
            let relative = ratio / size.aspect
            width = min(max(width, height * relative), maxWidth, maxHeight * relative)
            height = width / relative
        }
        return PixelRect(x: corner.isLeft ? anchorX - width : anchorX,
                         y: corner.isTop ? anchorY - height : anchorY, width: width, height: height)
    }
}
