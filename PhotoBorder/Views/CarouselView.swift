import SwiftUI

/// Slides for a swipeable post: single photos, photos split over two slides, or two stacked on one.
struct CarouselView: View {
    private struct Slide: Identifiable {
        let id: String
        let itemID: UUID
        let layout: FrameLayout
        let photos: [PhotoItem]
    }

    @StateObject private var workspace = Workspace()
    @StateObject private var stored = Stored("carouselSettings", default: CarouselSettings())
    @State private var items: [CarouselItem] = []
    @State private var selection: UUID?
    @State private var cropping: PhotoItem?
    @State private var showsAdvanced = false
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false

    private var settings: CarouselSettings { stored.value }
    private var selectedIndex: Int? { items.firstIndex { $0.id == selection } }

    private var slides: [Slide] {
        items.flatMap { item -> [Slide] in
            let photos = item.photoIDs.compactMap { workspace.photo($0) }
            guard photos.count == item.photoIDs.count else { return [] }
            let layouts: [FrameLayout]
            switch item.content {
            case .single: layouts = [.single(photo: photos[0].croppedSize, settings: settings)]
            case .split: layouts = FrameLayout.split(photo: photos[0].croppedSize, settings: settings)
            case .stacked:
                layouts = [.stacked(photos[0].croppedSize, photos[1].croppedSize, settings: settings)]
            }
            return layouts.enumerated().map { index, layout in
                Slide(id: "\(item.id)-\(index)", itemID: item.id, layout: layout, photos: photos)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    EmptyWorkspace(title: "Create a carousel", symbol: "rectangle.split.3x1",
                                   text: "Split a panorama across two slides, or stack two photos on one.",
                                   isPickingPhotos: $isPickingPhotos, isPickingFiles: $isPickingFiles)
                } else {
                    editor
                }
            }
            .navigationTitle(items.isEmpty ? "Carousel" : "Carousel · \(slides.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
            .modifier(WorkspaceChrome(workspace: workspace, isPickingPhotos: $isPickingPhotos,
                                      isPickingFiles: $isPickingFiles) { added in
                items += added.map { CarouselItem(content: .single($0)) }
                if selection == nil { selection = items.first?.id }
            })
        }
        .fullScreenCover(item: $cropping) { photo in
            CropView(photo: photo) { workspace.setCrop($0, for: photo.id) }
        }
    }

    // MARK: Editor

    private var editor: some View {
        VStack(spacing: 0) {
            strip
            actions
            Divider()
            ScrollView {
                controls.padding()
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    /// Slides sit edge to edge, as they do while swiping through the post.
    private var strip: some View {
        let slides = self.slides
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                        Button { selection = slide.itemID } label: {
                            FramePreview(layout: slide.layout, photos: slide.photos.map(\.display),
                                         style: settings.style)
                        }
                        .buttonStyle(.plain)
                        .overlay {
                            if slide.itemID == selection {
                                Rectangle().strokeBorder(Color.accentColor, lineWidth: 3)
                            }
                        }
                        .overlay(alignment: .leading) {
                            if index > 0 { Rectangle().fill(Color.secondary.opacity(0.4)).frame(width: 1) }
                        }
                        .accessibilityLabel("Slide \(index + 1) of \(slides.count)")
                        .accessibilityAddTraits(slide.itemID == selection ? .isSelected : [])
                        .id(slide.id)
                    }
                }
                .padding(16)
            }
            .background(Color(.secondarySystemBackground))
            .onChange(of: selection) { _, id in
                guard let target = slides.first(where: { $0.itemID == id }) else { return }
                withAnimation { proxy.scrollTo(target.id) }
            }
        }
    }

    private var actions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                if let index = selectedIndex {
                    let item = items[index]
                    switch item.content {
                    case .single:
                        Button("Split", systemImage: "rectangle.split.2x1") { items.toggleSplit(at: index) }
                        Button("Stack", systemImage: "square.stack") { items.stack(at: index) }
                            .disabled(!items.canStack(at: index))
                            .accessibilityHint("Puts the next photo on this slide")
                    case .split:
                        Button("Join", systemImage: "rectangle") { items.toggleSplit(at: index) }
                    case .stacked:
                        Button("Unstack", systemImage: "square.stack.3d.up.slash") { items.unstack(at: index) }
                    }
                    cropButton(item)
                    Button("Move Left", systemImage: "arrow.left") { items.swapAt(index, index - 1) }
                        .disabled(index == 0)
                    Button("Move Right", systemImage: "arrow.right") { items.swapAt(index, index + 1) }
                        .disabled(index == items.count - 1)
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(at: index) }
                }
            }
            .font(.subheadline)
            .padding(.horizontal)
            .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private func cropButton(_ item: CarouselItem) -> some View {
        if item.photoIDs.count == 1 {
            Button("Crop", systemImage: "crop") { cropping = workspace.photo(item.photoIDs[0]) }
        } else {
            Menu("Crop", systemImage: "crop") {
                Button("First Photo") { cropping = workspace.photo(item.photoIDs[0]) }
                Button("Second Photo") { cropping = workspace.photo(item.photoIDs[1]) }
            }
        }
    }

    private func delete(at index: Int) {
        let removed = items.remove(at: index)
        workspace.remove(removed.photoIDs)
        selection = items.isEmpty ? nil : items[min(index, items.count - 1)].id
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 20) {
            BorderSlider(style: $stored.value.style)
            VStack(alignment: .leading, spacing: 8) {
                Text("Aspect ratio")
                ChipRow(options: AspectRatio.carousel, isSelected: { settings.ratio == $0 }, label: \.rawValue,
                        action: { stored.value.ratio = $0 })
            }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Use recommended size", isOn: $stored.value.usesRecommendedSize)
                if !settings.usesRecommendedSize {
                    PixelField(title: "Longest edge", pixels: $stored.value.maxEdge)
                }
                Text(verbatim: "\(settings.slideSize.width) × \(settings.slideSize.height) px per slide")
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            DisclosureGroup("Color, outline, quality, sharpening", isExpanded: $showsAdvanced) {
                AdvancedStyleControls(style: $stored.value.style, photoColors: selectedColors)
                    .padding(.top, 12)
            }
        }
    }

    private var selectedColors: [RGBColor] {
        guard let index = selectedIndex else { return [] }
        return workspace.photo(items[index].photoIDs[0])?.colors ?? []
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            if !items.isEmpty {
                AddMenu(isPickingPhotos: $isPickingPhotos, isPickingFiles: $isPickingFiles)
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Remove All", systemImage: "trash", role: .destructive) {
                        items = []
                        selection = nil
                        workspace.remove(workspace.photos.map(\.id))
                    }
                }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !items.isEmpty {
                Button("Share", systemImage: "square.and.arrow.up") { Task { await workspace.share(jobs) } }
                Button("Save", systemImage: "square.and.arrow.down") { Task { await workspace.save(jobs) } }
            }
        }
    }

    private var jobs: [RenderJob] {
        slides.enumerated().map { index, slide in
            RenderJob(sources: slide.photos.map(\.source), layout: slide.layout, style: settings.style,
                      name: String(format: "carousel-%02d", index + 1))
        }
    }
}
