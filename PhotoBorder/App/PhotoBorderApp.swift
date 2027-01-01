import SwiftUI

@main
struct PhotoBorderApp: App {
    init() {
        Workspace.clearTemporaryFiles()
        #if DEBUG
        if SampleMode.isOn { SampleMode.resetSettings() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                BorderEditorView()
                    .tabItem { Label("Border", systemImage: "photo.artframe") }
                CarouselView()
                    .tabItem { Label("Carousel", systemImage: "rectangle.split.3x1") }
            }
        }
    }
}
