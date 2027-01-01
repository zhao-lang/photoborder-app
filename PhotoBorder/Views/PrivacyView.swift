import SwiftUI

/// The App Store requires the policy inside the app too. Keep it in step with docs/app-store/privacy-policy.md.
struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    private static let sections: [(title: String, text: String)] = [
        ("No data collection", "PhotoBorder doesn’t collect, sell or share any personal data. It has no accounts, ads, analytics or tracking, and it doesn’t send your photos anywhere."),
        ("Your photos", "The app opens only the photos you choose and edits them on your device. It works on temporary copies, which it clears the next time it starts. Your originals aren’t changed."),
        ("Saving and sharing", "Finished images go to your photo library, or to the app or person you choose in the share sheet. That app’s own privacy policy then applies."),
        ("Photo details", "Finished images keep details from the original, such as the date, camera and location. Anyone you send an image to may be able to see them."),
        ("Settings", "Your border and carousel settings are stored on your device. Deleting the app deletes them."),
        ("Contact", "For questions, use the support link on PhotoBorder’s App Store page."),
    ]

    var body: some View {
        NavigationStack {
            List(Self.sections, id: \.title) { section in
                VStack(alignment: .leading, spacing: 4) {
                    Text(section.title).font(.headline)
                    Text(section.text)
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("Privacy Policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
