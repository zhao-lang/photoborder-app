import SwiftUI

/// Draws a layout on screen the way the renderer draws it into a file.
struct FramePreview: View {
    let layout: FrameLayout
    let photos: [CGImage]
    let style: FrameStyle
    var edgeLine = 0.0

    var body: some View {
        Canvas { context, size in
            let scale = Double(size.width) / Double(layout.canvas.width)
            func scaled(_ rect: PixelRect) -> CGRect {
                CGRect(x: rect.x * scale, y: rect.y * scale, width: rect.width * scale, height: rect.height * scale)
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(style.borderColor)))
            for slot in layout.slots where photos.indices.contains(slot.photo) {
                let frame = scaled(slot.frame)
                // Split slides show half: place the whole photo and clip it.
                var whole = slot.frame
                whole.width /= slot.source.upperBound - slot.source.lowerBound
                whole.x -= slot.source.lowerBound * whole.width
                context.drawLayer { layer in
                    layer.clip(to: Path(frame))
                    layer.draw(Image(decorative: photos[slot.photo], scale: 1),
                               in: scaled(whole))
                }
            }
            for bar in layout.outlineRects(style) {
                context.fill(Path(scaled(bar)), with: .color(Color(style.outlineColor)))
            }
            if edgeLine > 0 {
                for bar in layout.edgeLineRects(edgeLine) {
                    context.fill(Path(scaled(bar)), with: .color(.black))
                }
            }
        }
        .aspectRatio(layout.canvas.aspect, contentMode: .fit)
    }
}

extension Color {
    init(_ color: RGBColor) {
        self.init(.sRGB, red: color.red, green: color.green, blue: color.blue)
    }
}
