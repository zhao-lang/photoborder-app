import SwiftUI

struct CropView: View {
    private enum Shape: Hashable {
        case original, free, ratio(AspectRatio)

        static let all: [Shape] = [.original, .free]
            + AspectRatio.allCases.filter { $0.value != nil }.map { .ratio($0) }

        var label: String {
            switch self {
            case .original: return "Original"
            case .free: return "Free"
            case .ratio(let ratio): return ratio.rawValue
            }
        }
    }

    let photo: PhotoItem
    let onApply: (Crop) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var crop: Crop
    @State private var image: CGImage
    @State private var shape: Shape
    /// Crop at the start of the drag in progress.
    @State private var dragStart: PixelRect?

    init(photo: PhotoItem, onApply: @escaping (Crop) -> Void) {
        self.photo = photo
        self.onApply = onApply
        _crop = State(initialValue: photo.crop)
        _image = State(initialValue: (try? PhotoRenderer.rotate(photo.preview, quarterTurns: photo.crop.quarterTurns))
            ?? photo.preview)
        // An earlier crop can have any shape, so don't force one onto it.
        _shape = State(initialValue: photo.crop.rect == Crop().rect ? .original : .free)
    }

    private var rotatedSize: PixelSize { crop.rotatedSize(of: photo.size) }

    private var ratio: Double? {
        switch shape {
        case .original: return rotatedSize.aspect
        case .free: return nil
        case .ratio(let ratio): return ratio.value
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                GeometryReader { proxy in
                    let scale = min(proxy.size.width / CGFloat(image.width), proxy.size.height / CGFloat(image.height))
                    let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                    cropArea(size)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                .padding(24)

                HStack {
                    Text(verbatim: "\(crop.size(of: photo.size).width) × \(crop.size(of: photo.size).height) px")
                        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    Button("Rotate", systemImage: "rotate.right", action: rotate)
                }
                .padding(.horizontal)

                ChipRow(options: Shape.all, isSelected: { shape == $0 }, label: \.label) { newShape in
                    shape = newShape
                    if let ratio { crop.rect = Crop.centeredRect(ratio: ratio, in: rotatedSize) }
                }
                .padding([.horizontal, .bottom])
            }
            .navigationTitle("Crop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Reset", action: reset) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(crop)
                        dismiss()
                    }
                }
            }
        }
    }

    private func rotate() {
        guard let rotated = try? PhotoRenderer.rotate(photo.preview, quarterTurns: crop.quarterTurns + 1) else { return }
        image = rotated
        crop = crop.rotated()
        // A fixed shape such as 4:5 stays 4:5 when the photo turns.
        if case .ratio = shape, let ratio { crop.rect = Crop.centeredRect(ratio: ratio, in: rotatedSize) }
    }

    private func reset() {
        crop = Crop()
        image = photo.preview
        shape = .original
    }

    // MARK: Crop area

    private func cropArea(_ size: CGSize) -> some View {
        let width = Double(size.width), height = Double(size.height)
        let rect = CGRect(x: crop.rect.x * width, y: crop.rect.y * height,
                          width: crop.rect.width * width, height: crop.rect.height * height)
        return ZStack(alignment: .topLeading) {
            Image(decorative: image, scale: 1).resizable()
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(rect)
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

            grid
                .frame(width: rect.width, height: rect.height)
                .contentShape(Rectangle())
                .position(x: rect.midX, y: rect.midY)
                .gesture(drag(in: size) { Crop.moved($0, dx: $1, dy: $2) })

            ForEach(Crop.Corner.allCases, id: \.self) { corner in
                Circle()
                    .fill(.white)
                    .shadow(radius: 2)
                    .frame(width: 18, height: 18)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .position(x: corner.isLeft ? rect.minX : rect.maxX, y: corner.isTop ? rect.minY : rect.maxY)
                    .gesture(drag(in: size) {
                        Crop.resized($0, corner: corner, dx: $1, dy: $2, ratio: ratio, in: rotatedSize)
                    })
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "crop")
    }

    private var grid: some View {
        GeometryReader { proxy in
            Path { path in
                let size = proxy.size
                path.addRect(CGRect(origin: .zero, size: size))
                for third in 1...2 {
                    let x = size.width * CGFloat(third) / 3, y = size.height * CGFloat(third) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.8), lineWidth: 1)
        }
    }

    private func drag(in size: CGSize, change: @escaping (PixelRect, Double, Double) -> PixelRect) -> some Gesture {
        DragGesture(coordinateSpace: .named("crop"))
            .onChanged { value in
                let start = dragStart ?? crop.rect
                dragStart = start
                crop.rect = change(start, Double(value.translation.width / size.width),
                                   Double(value.translation.height / size.height))
            }
            .onEnded { _ in dragStart = nil }
    }
}
