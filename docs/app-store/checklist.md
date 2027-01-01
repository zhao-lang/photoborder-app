# App Store checklist

## Accounts and decisions

- [ ] Join the Apple Developer Program (paid, yearly).
- [ ] Check that the name "PhotoBorder" is free when you create the app record. Have a second choice ready.
- [ ] Register the bundle ID `com.nommer.photoborder` in your developer account, and use it for the app record.
- [ ] Check that you like the app icon. To change it, edit `design/app-icon.svg` and export it as a 1024 × 1024 PNG without transparency to `PhotoBorder/Assets.xcassets/AppIcon.appiconset/icon.png`.

## Documents

- [ ] Check that the [privacy policy](https://zhao-lang.github.io/photoborder-app/privacy/) and [support page](https://zhao-lang.github.io/photoborder-app/support/) open without signing in. Their source is in `site/`, and pushing a change to `main` republishes them.
- [ ] Have someone qualified read the privacy policy if you need legal certainty. It is a plain description of what the app does.
- [ ] If you ever add analytics, ads or uploads, update the policy, `PrivacyView.swift`, `PrivacyInfo.xcprivacy` and the App privacy answers.

## Screenshots

- [ ] iPhone 6.9-inch, for example 1320 × 2868: at least one, up to ten.
- [ ] iPad 13-inch, for example 2064 × 2752: at least one, because the app also runs on iPad.
- [ ] Use photos you own. Check the accepted sizes in App Store Connect before exporting.

## Testing

- [ ] On a real iPhone: pick from the library, save, share, deny and then allow Photos access, and save 20 or more full-size photos.
- [ ] Look at every screen on iPhone and iPad, in light and dark mode and with large text.

## Upload

- [ ] Use Xcode 26 or later. Apple has required it, with the iOS 26 SDK, since 28 April 2026. Look over the app again in that version, since system controls look different.
- [ ] Set your team, then Product > Archive > Distribute App.
- [ ] Try the build through TestFlight.
- [ ] Fill in the listing from `listing.md`, select the build and submit.
- [ ] Raise `CURRENT_PROJECT_VERSION` in `scripts/generate_project.rb` for every later upload.
