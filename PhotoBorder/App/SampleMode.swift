#if DEBUG
import UIKit

/// Launching with `-samplePhotos` opens each tool with two generated photos and default settings.
/// The screen tests use it because the system photo picker can't be driven reliably.
enum SampleMode {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-samplePhotos")

    static func resetSettings() {
        for key in ["borderSettings", "carouselSettings"] { UserDefaults.standard.removeObject(forKey: key) }
    }

    /// Two 1200 × 800 JPEGs.
    static func makePhotos() throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Samples-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 1200, height: 800)
        return try [UIColor.systemBlue, .systemOrange].enumerated().map { index, sky in
            let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { context in
                sky.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor.systemYellow.setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 850, y: 100, width: 180, height: 180))
                UIColor.systemGreen.setFill()
                context.fill(CGRect(x: 0, y: 550, width: 1200, height: 250))
            }
            let url = folder.appendingPathComponent("Sample \(index + 1).jpg")
            try data.write(to: url)
            return url
        }
    }
}
#endif
