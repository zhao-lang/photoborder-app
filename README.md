# PhotoBorder

A native iOS app (SwiftUI, iOS 17+) that adds borders to photos and builds carousel slides.
Photos are processed on the device and never uploaded.

**Border:** put the same border on up to 50 photos. Set its size, aspect ratio (or a custom one), color
(including colors taken from the photo), outline, quality, sharpening and pixel size. Crop and rotate each photo.
Presets cover white, black, square and passport formats.

**Carousel:** build slides for a swipeable post. Split a photo across two slides, stack two on one, and reorder them.

Exports are JPEGs that keep the original's capture date, camera and **location**.

## Run it

Open `PhotoBorder.xcodeproj` in Xcode 15 or later, choose your team under Signing & Capabilities, then run.

After adding or removing files, regenerate the project (this resets signing settings, so change those in the script):

    gem install xcodeproj
    ruby scripts/generate_project.rb

### Without a Mac

In the repository's Actions tab, run **Unsigned iPhone build** and download `PhotoBorder-unsigned` from the finished run.
Unzip it, then sign and install the `.ipa` with a tool such as Sideloadly or AltStore. With a free Apple ID the app
stops opening after 7 days and has to be signed again.

## Publish it

Start with [the App Store checklist](docs/app-store/checklist.md). The same folder has the listing text. The privacy policy and support page are in `site/` and published with GitHub Pages.

## Code

- `PhotoBorder/Core`: layout, crop and color logic without UI. Test it with `swift test` on macOS or Linux.
- `PhotoBorder/App`: reading, rendering, saving and sharing.
- `PhotoBorder/Views`: the two tools and the crop screen. Previews and exports share one layout.
- `Tests`: logic, exported files (pixels and metadata) and screens. Run them all with Product > Test in Xcode.
