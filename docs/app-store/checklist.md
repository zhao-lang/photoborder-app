# App Store checklist

## Accounts and decisions

- [ ] Join the Apple Developer Program (paid, yearly).
- [ ] Check that the name "PhotoBorder" is free when you create the app record. Have a second choice ready.
- [ ] Choose a bundle ID. Replace `com.example.photoborder` (two places) in `scripts/generate_project.rb`, then run the script.
- [ ] Replace the placeholder app icon in `PhotoBorder/Assets.xcassets/AppIcon.appiconset` (1024 × 1024, no transparency).
- [ ] Decide whether to keep the "Instagram" wording in the app. It only describes image sizes, but it is another company's trademark. Keep it out of the name, keywords and screenshots.

## Documents

- [ ] Fill in every `[PLACEHOLDER]` in this folder. Find them with `grep -rnE '\[[A-Z ]{4,}\]' docs/app-store`.
- [ ] Publish `privacy-policy.md` and `support.md` at public web addresses. Links into a private repository won't work.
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
