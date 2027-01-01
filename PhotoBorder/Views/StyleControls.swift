import SwiftUI

/// Row of tappable options that scrolls when it doesn't fit.
struct ChipRow<Option: Hashable>: View {
    let options: [Option]
    let isSelected: (Option) -> Bool
    let label: (Option) -> String
    let action: (Option) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { option in
                    let selected = isSelected(option)
                    Button { action(option) } label: {
                        Text(label(option))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(selected ? Color(.systemBackground) : Color.primary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(selected ? Color.primary : Color(.secondarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}

struct ValueSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) { Text(valueText).monospacedDigit() }
                .accessibilityHidden(true)
            Slider(value: $value, in: range, step: step) { Text(title) }
                .accessibilityValue(valueText)
        }
    }
}

struct BorderSlider: View {
    @Binding var style: FrameStyle

    var body: some View {
        ValueSlider(title: "Border", valueText: "\(Int(style.borderPercent))%",
                    value: $style.borderPercent, range: FrameStyle.borderRange, step: 1)
    }
}

/// Colour, outline, quality and sharpening.
struct AdvancedStyleControls: View {
    @Binding var style: FrameStyle
    let photoColors: [RGBColor]

    private static let qualities: [(String, Double)] = [("Low", 60), ("Medium", 80), ("High", 92), ("Maximum", 99)]
    private static let sharpness: [(String, Double)] = [
        ("None", 0), ("Subtle", 0.5), ("Medium", 0.8), ("Strong", 1.2), ("Very Strong", 2), ("Maximum", 3.5),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Border color")
                ColorRow(color: $style.borderColor, presets: [
                    ("White", .white), ("Black", .black), ("Light gray", .lightGray), ("Gray", .gray),
                ])
                if !photoColors.isEmpty {
                    Text("From this photo").font(.footnote).foregroundStyle(.secondary)
                    ColorRow(color: $style.borderColor, presets: photoColors.enumerated().map {
                        ("Photo color \($0.offset + 1)", $0.element)
                    }, showsPicker: false)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Outline", isOn: $style.outlineEnabled)
                if style.outlineEnabled {
                    ColorRow(color: $style.outlineColor, presets: [("Black", .black), ("White", .white)])
                    ValueSlider(title: "Outline width", valueText: "\(Int(style.outlinePoints)) pt",
                                value: $style.outlinePoints, range: FrameStyle.outlineRange, step: 1)
                    Text("Limited to the space the border leaves.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ValueSlider(title: "Export quality", valueText: "\(Int(style.quality))%",
                            value: $style.quality, range: FrameStyle.qualityRange, step: 1)
                presetRow(Self.qualities, value: $style.quality)
            }

            VStack(alignment: .leading, spacing: 8) {
                ValueSlider(title: "Sharpening", valueText: String(format: "%.1f", style.sharpening),
                            value: $style.sharpening, range: FrameStyle.sharpeningRange, step: 0.1)
                presetRow(Self.sharpness, value: $style.sharpening)
                Text("Applied when you save or share, not in the preview.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func presetRow(_ presets: [(String, Double)], value: Binding<Double>) -> some View {
        ChipRow(options: presets.map(\.1),
                isSelected: { abs($0 - value.wrappedValue) < 0.01 },
                label: { option in presets.first { $0.1 == option }?.0 ?? "" },
                action: { value.wrappedValue = $0 })
    }
}

struct ColorRow: View {
    @Binding var color: RGBColor
    let presets: [(name: String, color: RGBColor)]
    var showsPicker = true

    var body: some View {
        HStack(spacing: 10) {
            ForEach(presets, id: \.name) { preset in
                Button { color = preset.color } label: {
                    Circle()
                        .fill(Color(preset.color))
                        .overlay { Circle().strokeBorder(Color.secondary.opacity(0.5)) }
                        .frame(width: 32, height: 32)
                        .padding(4)
                        .overlay {
                            if color == preset.color { Circle().strokeBorder(Color.accentColor, lineWidth: 2) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preset.name)
                .accessibilityAddTraits(color == preset.color ? .isSelected : [])
            }
            if showsPicker {
                ColorPicker("Custom color", selection: custom, supportsOpacity: false).labelsHidden()
            }
        }
    }

    private var custom: Binding<Color> {
        Binding {
            Color(color)
        } set: { newValue in
            // Convert through Core Graphics: picker colours can be Display P3 or greyscale.
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let parts = UIColor(newValue).cgColor
                    .converted(to: space, intent: .defaultIntent, options: nil)?.components,
                  parts.count >= 3 else { return }
            let channels = parts.map { Double(min(max($0, 0), 1)) }
            color = RGBColor(red: channels[0], green: channels[1], blue: channels[2])
        }
    }
}

struct PixelField: View {
    let title: String
    @Binding var pixels: Int

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("2048", value: Binding(get: { pixels }, set: { pixels = min(max($0, 16), 20_000) }),
                          format: .number.grouping(.never))
                    // Unlike the number pad, this keyboard has a return key.
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                Text("px")
            }
        }
    }
}
