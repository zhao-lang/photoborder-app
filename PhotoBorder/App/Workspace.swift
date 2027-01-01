import Photos
import PhotosUI
import SwiftUI

struct PhotoItem: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    /// Upright size, before cropping.
    let size: PixelSize
    /// Downscaled, upright and uncropped.
    let preview: CGImage
    let colors: [RGBColor]
    var crop = Crop()
    /// `preview` with the crop applied.
    var display: CGImage

    var croppedSize: PixelSize { crop.size(of: size) }
    var source: RenderJob.Source { RenderJob.Source(url: url, size: size, crop: crop) }

    init(url: URL, name: String) throws {
        self.url = url
        self.name = name
        size = try PhotoRenderer.uprightSize(url)
        preview = try PhotoRenderer.decode(url, longestEdge: min(1200, max(size.width, size.height)))
        colors = PhotoRenderer.colors(in: preview)
        display = preview
    }
}

/// Copies the picked file, because the system deletes the original once the transfer ends.
struct PickedPhoto: Transferable {
    let url: URL
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { try PickedPhoto(copying: $0.file) }
    }

    init(copying file: URL) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Imports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(file.pathExtension)
        name = file.deletingPathExtension().lastPathComponent
        try FileManager.default.copyItem(at: file, to: url)
    }
}

struct SharedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// Settings that survive a relaunch.
@MainActor
final class Stored<Value: Codable>: ObservableObject {
    private let key: String
    @Published var value: Value {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key) }
    }

    init(_ key: String, default initial: Value) {
        self.key = key
        value = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(Value.self, from: $0) } ?? initial
    }
}

/// The open photos of one tool, plus loading, saving and sharing.
@MainActor
final class Workspace: ObservableObject {
    static let maxPhotos = 50

    @Published private(set) var photos: [PhotoItem] = []
    /// Non-nil while loading or exporting.
    @Published private(set) var progress: String?
    @Published var message: String?
    @Published var shared: SharedFiles?

    var isBusy: Bool { progress != nil }

    nonisolated static func clearTemporaryFiles() {
        for folder in ["Imports", "Exports"] {
            try? FileManager.default.removeItem(
                at: FileManager.default.temporaryDirectory.appendingPathComponent(folder))
        }
    }

    func photo(_ id: UUID?) -> PhotoItem? { photos.first { $0.id == id } }

    // MARK: Photos

    func load(_ picks: [PhotosPickerItem]) async -> [UUID] {
        await load(picks) { pick in
            guard let photo = try await pick.loadTransferable(type: PickedPhoto.self) else {
                throw PhotoError.unreadable
            }
            return photo
        }
    }

    func load(_ files: [URL]) async -> [UUID] {
        await load(files) { file in
            let isScoped = file.startAccessingSecurityScopedResource()
            defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
            return try PickedPhoto(copying: file)
        }
    }

    /// Returns the ids of the photos that could be opened.
    private func load<Item>(_ items: [Item], copy: (Item) async throws -> PickedPhoto) async -> [UUID] {
        guard !isBusy else { return [] }
        defer { progress = nil }
        let accepted = items.prefix(Self.maxPhotos - photos.count)
        var added: [UUID] = []
        for (index, item) in accepted.enumerated() {
            progress = "Loading \(index + 1) of \(accepted.count)"
            do {
                let picked = try await copy(item)
                let photo = try await Task.detached(priority: .userInitiated) {
                    try PhotoItem(url: picked.url, name: picked.name)
                }.value
                photos.append(photo)
                added.append(photo.id)
            } catch {
                continue
            }
        }
        if accepted.count < items.count {
            message = "You can work on up to \(Self.maxPhotos) photos at once."
        } else if added.count < accepted.count {
            message = "\(accepted.count - added.count) of \(accepted.count) photos couldn’t be opened."
        }
        return added
    }

    func remove(_ ids: [UUID]) {
        for photo in photos where ids.contains(photo.id) { try? FileManager.default.removeItem(at: photo.url) }
        photos.removeAll { ids.contains($0.id) }
    }

    func setCrop(_ crop: Crop, for id: UUID) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        do {
            photos[index].display = try PhotoRenderer.apply(crop, to: photos[index].preview)
            photos[index].crop = crop
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: Export

    func save(_ jobs: [RenderJob]) async {
        guard !isBusy, !jobs.isEmpty else { return }
        defer { progress = nil }
        progress = "Preparing"
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            message = PhotoError.photosAccessDenied.localizedDescription
            return
        }
        let folder = Self.newExportFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var saved = 0
        do {
            for (index, job) in jobs.enumerated() {
                progress = "Saving \(index + 1) of \(jobs.count)"
                let file = try await Self.export(job, to: folder)
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil)
                }
                try? FileManager.default.removeItem(at: file)
                saved += 1
            }
            message = saved == 1 ? "Saved to Photos." : "\(saved) images saved to Photos."
        } catch {
            message = "Saved \(saved) of \(jobs.count). \(error.localizedDescription)"
        }
    }

    func share(_ jobs: [RenderJob]) async {
        guard !isBusy, !jobs.isEmpty else { return }
        defer { progress = nil }
        let folder = Self.newExportFolder()
        do {
            var urls: [URL] = []
            for (index, job) in jobs.enumerated() {
                progress = "Preparing \(index + 1) of \(jobs.count)"
                // A folder each, so photos that share a name don't overwrite one another.
                urls.append(try await Self.export(job, to: folder.appendingPathComponent("\(index)")))
            }
            shared = SharedFiles(urls: urls)
        } catch {
            message = error.localizedDescription
        }
    }

    private static func newExportFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Exports/\(UUID().uuidString)", isDirectory: true)
    }

    private static func export(_ job: RenderJob, to folder: URL) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try autoreleasepool { try PhotoRenderer.export(job, to: folder) }
        }.value
    }
}
