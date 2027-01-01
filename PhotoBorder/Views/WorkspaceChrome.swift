import PhotosUI
import SwiftUI

/// Pickers, progress, messages and the share sheet, shared by both tools.
struct WorkspaceChrome: ViewModifier {
    @ObservedObject var workspace: Workspace
    @Binding var isPickingPhotos: Bool
    @Binding var isPickingFiles: Bool
    let onAdd: ([UUID]) -> Void

    @State private var picks: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .disabled(workspace.isBusy)
            .overlay {
                if let progress = workspace.progress {
                    ProgressView(progress)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .photosPicker(isPresented: $isPickingPhotos, selection: $picks,
                          maxSelectionCount: max(1, Workspace.maxPhotos - workspace.photos.count),
                          selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
            .onChange(of: picks) { _, newPicks in
                guard !newPicks.isEmpty else { return }
                picks = []
                Task { onAdd(await workspace.load(newPicks)) }
            }
            .fileImporter(isPresented: $isPickingFiles, allowedContentTypes: [.image],
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let files): Task { onAdd(await workspace.load(files)) }
                case .failure(let error): workspace.message = error.localizedDescription
                }
            }
            .alert(workspace.message ?? "", isPresented: Binding(
                get: { workspace.message != nil },
                set: { if !$0 { workspace.message = nil } }
            )) {
                Button("OK", role: .cancel) {}
            }
            .sheet(item: $workspace.shared) { ShareSheet(urls: $0.urls) }
            #if DEBUG
            .task {
                guard SampleMode.isOn, workspace.photos.isEmpty,
                      let files = try? SampleMode.makePhotos() else { return }
                onAdd(await workspace.load(files))
            }
            #endif
    }
}

struct AddMenu: View {
    @Binding var isPickingPhotos: Bool
    @Binding var isPickingFiles: Bool

    var body: some View {
        Menu("Add Photos", systemImage: "plus") {
            Button("Photo Library", systemImage: "photo.on.rectangle") { isPickingPhotos = true }
            Button("Files", systemImage: "folder") { isPickingFiles = true }
        }
    }
}

struct EmptyWorkspace: View {
    let title: String
    let symbol: String
    let text: String
    @Binding var isPickingPhotos: Bool
    @Binding var isPickingFiles: Bool
    @State private var showsPrivacy = false

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(text)
        } actions: {
            Button("Choose Photos") { isPickingPhotos = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Button("Browse Files") { isPickingFiles = true }
            Button("Privacy Policy") { showsPrivacy = true }
                .font(.footnote)
        }
        .sheet(isPresented: $showsPrivacy) { PrivacyView() }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
