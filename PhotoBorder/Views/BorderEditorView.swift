import SwiftUI

/// Same border on one or many photos.
struct BorderEditorView: View {
    @StateObject private var workspace = Workspace()
    @StateObject private var stored = Stored("borderSettings", default: BorderSettings())
    @State private var selection: UUID?
    @State private var cropping: PhotoItem?
    @State private var showsAdvanced = false
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false

    private var settings: BorderSettings { stored.value }
    private var current: PhotoItem? { workspace.photo(selection) ?? workspace.photos.first }
    private var edgeLine: Double {
        settings.passport != nil && settings.passportEdgeLine ? PassportSize.edgeLinePixels : 0
    }

    var body: some View {
        NavigationStack {
            Group {
                if workspace.photos.isEmpty {
                    EmptyWorkspace(title: "Add a border to your photos", symbol: "photo.artframe",
                                   text: "One photo or a whole set. They never leave this device.",
                                   isPickingPhotos: $isPickingPhotos, isPickingFiles: $isPickingFiles)
                } else {
                    editor
                }
            }
            .navigationTitle("Border")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
            .modifier(WorkspaceChrome(workspace: workspace, isPickingPhotos: $isPickingPhotos,
                                      isPickingFiles: $isPickingFiles) { added in
                if selection == nil { selection = added.first }
            })
        }
        .fullScreenCover(item: $cropping) { photo in
            CropView(photo: photo) { workspace.setCrop($0, for: photo.id) }
        }
    }

    // MARK: Preview

    private var editor: some View {
        VStack(spacing: 0) {
            TabView(selection: $selection) {
                ForEach(workspace.photos) { photo in
                    preview(photo).padding(20).tag(Optional(photo.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color(.secondarySystemBackground))
            photoBar
            Divider()
            ScrollView {
                controls.padding()
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder
    private func preview(_ photo: PhotoItem) -> some View {
        if let layout = FrameLayout.border(photo: photo.croppedSize, settings: settings) {
            FramePreview(layout: layout, photos: [photo.display], style: settings.style, edgeLine: edgeLine)
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                .accessibilityElement()
                .accessibilityLabel("Preview of \(photo.name)")
        } else {
            Text("Enter a custom ratio such as 65:24").foregroundStyle(.secondary)
        }
    }

    private var photoBar: some View {
        HStack {
            if let photo = current {
                Button("Crop", systemImage: "crop") { cropping = photo }
                Spacer()
                VStack {
                    if workspace.photos.count > 1,
                       let index = workspace.photos.firstIndex(where: { $0.id == photo.id }) {
                        Text("\(index + 1) of \(workspace.photos.count)")
                    }
                    if let size = FrameLayout.border(photo: photo.croppedSize, settings: settings)?.canvas {
                        Text(verbatim: "\(size.width) × \(size.height) px").foregroundStyle(.secondary)
                    }
                }
                .font(.footnote.monospacedDigit())
                Spacer()
                Menu("Remove", systemImage: "trash") {
                    Button("Remove This Photo", role: .destructive) { remove(photo) }
                    if workspace.photos.count > 1 {
                        Button("Remove All", role: .destructive) {
                            workspace.remove(workspace.photos.map(\.id))
                            selection = nil
                        }
                    }
                }
            }
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal)
        .frame(minHeight: 44)
    }

    private func remove(_ photo: PhotoItem) {
        let index = workspace.photos.firstIndex { $0.id == photo.id } ?? 0
        workspace.remove([photo.id])
        selection = workspace.photos.isEmpty ? nil : workspace.photos[min(index, workspace.photos.count - 1)].id
    }

    // MARK: Controls

    private var controls: some View {
        VStack(alignment: .leading, spacing: 20) {
            BorderSlider(style: $stored.value.style)
            shape
            resize
            DisclosureGroup("Color, outline, quality, sharpening", isExpanded: $showsAdvanced) {
                AdvancedStyleControls(style: $stored.value.style, photoColors: current?.colors ?? [])
                    .padding(.top, 12)
            }
        }
    }

    private var shape: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Aspect ratio")
            ChipRow(options: AspectRatio.allCases,
                    isSelected: { settings.passport == nil && settings.ratio == $0 },
                    label: \.rawValue,
                    action: { stored.value.ratio = $0; stored.value.passport = nil })
            if let passport = settings.passport {
                Text("Passport photo, \(passport.label) at \(PassportSize.dpi) DPI. Crop to frame the face.")
                    .font(.footnote).foregroundStyle(.secondary)
                Toggle("Cutting line", isOn: $stored.value.passportEdgeLine)
            } else if settings.ratio == .custom {
                TextField("Width:height, such as 65:24", text: $stored.value.customRatio)
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    @ViewBuilder
    private var resize: some View {
        if settings.passport == nil {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Resize", isOn: $stored.value.resizeEnabled)
                if settings.resizeEnabled {
                    PixelField(title: "Longest edge", pixels: $stored.value.maxEdge)
                    if let pixels = settings.ratio.recommendedPixels {
                        Button("Use recommended size (\(String(pixels)) px, sharpened)") {
                            stored.value.maxEdge = pixels
                            stored.value.style.sharpening = 0.8
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            if !workspace.photos.isEmpty {
                AddMenu(isPickingPhotos: $isPickingPhotos, isPickingFiles: $isPickingFiles)
                Menu("Presets", systemImage: "wand.and.stars") {
                    Button("White Border") { stored.value = .whiteBorder }
                    Button("Black Border") { stored.value = .blackBorder }
                    Button("Square Post") { stored.value = .squarePost }
                    ForEach(PassportSize.allCases) { size in
                        Button("Passport \(size.label)") { stored.value = .passport(size) }
                    }
                }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !workspace.photos.isEmpty {
                exportMenu("Share", symbol: "square.and.arrow.up") { await workspace.share($0) }
                exportMenu("Save", symbol: "square.and.arrow.down") { await workspace.save($0) }
            }
        }
    }

    @ViewBuilder
    private func exportMenu(_ verb: String, symbol: String, action: @escaping ([RenderJob]) async -> Void) -> some View {
        let isReady = current.flatMap(job) != nil
        if workspace.photos.count == 1 {
            Button(verb, systemImage: symbol) { Task { await action(workspace.photos.compactMap(job)) } }
                .disabled(!isReady)
        } else {
            Menu(verb, systemImage: symbol) {
                Button("\(verb) This Photo") { Task { await action([current].compactMap { $0 }.compactMap(job)) } }
                Button("\(verb) All \(workspace.photos.count)") {
                    Task { await action(workspace.photos.compactMap(job)) }
                }
            }
            .disabled(!isReady)
        }
    }

    private func job(_ photo: PhotoItem) -> RenderJob? {
        guard let layout = FrameLayout.border(photo: photo.croppedSize, settings: settings) else { return nil }
        return RenderJob(sources: [photo.source], layout: layout, style: settings.style, edgeLine: edgeLine,
                         dpi: settings.passport == nil ? nil : PassportSize.dpi, name: "\(photo.name)-border")
    }
}
