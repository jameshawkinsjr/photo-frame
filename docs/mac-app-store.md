# Mac App Store: store text and steps

The store build is ready to run but has not been uploaded. Nothing here is set up until
James creates the App Store Connect record and the certificates below.

## Store text

| Field | Text |
| --- | --- |
| Name | Photo Frame |
| Subtitle (30 characters max) | Full-screen photo slideshow |
| Category | Photography |
| Keywords (100 characters max) | photo,slideshow,pictures,album,gallery,frame,wallpaper,random,family,folder,display,screen,images |
| Price | Free (or as James decides) |
| Minimum macOS | 14.0 |
| Copyright | Copyright © 2026 James Hawkins |
| Export compliance | No non-exempt encryption (`ITSAppUsesNonExemptEncryption` is false in Info.plist) |
| App Privacy | Data Not Collected |
| Support URL | The repository's issues page, or a page James chooses |

### Description

Photo Frame turns a Mac into a full-screen photo album. Choose a folder once, and it shows
every photo in it and every sub-folder, at full screen, in random order.

- Each photo's date sits in the bottom-right corner: the date from the photo's own data where
  it has one, and the file's date where it doesn't.
- Works with large libraries. Photos start to appear while the folder is still being read, and
  the folder list is kept, so later starts are immediate.
- Rescans the folder every 12 hours, and on Rescan Now.
- Turns itself on and off at the times you set, and keeps the screen awake while it runs.
- Keys for pausing, moving by hand and showing the date. Press H to see them all.

Photo Frame does not collect, send or share anything. Your photos stay where they are, and the
app reads only the folder you choose.

## What the store build contains

- `swift/store.conf` names the app, the bundle ID (`io.devonshirelabs.photo-frame`), the
  entitlements (App Sandbox, read-only access to the chosen folder, and its bookmark), and the
  icon. `swift/Resources/PhotoFrame.icns` holds every size, up to 1024 pixels.
- `swift/Resources/PrivacyInfo.xcprivacy` declares the two required-reason APIs the app uses:
  file timestamps (for the photo date) and user defaults (for the saved folder). It declares no
  collected data and no tracking.
- `swift/scripts/store.sh` is copied from the shared kit (`devonshire-labs/kit/store/store.sh`).
  It refuses to run without the signing identities and the profile, and it runs only from a
  committed tree.

**Known gap:** the kit's `store.sh` copies only Info.plist, the icon and the profile into the
bundle. It does not copy `PrivacyInfo.xcprivacy`. Add that copy to the kit before the first
upload, or App Store processing will reject the build. This is a change to the shared kit, not
to this repository.

## James's steps, in order

1. In the Apple Developer portal, register the App ID `io.devonshirelabs.photo-frame`. No extra
   capabilities are needed: the App Sandbox is set by the entitlements file.
2. In App Store Connect, create a new macOS app with that bundle ID, name Photo Frame, and SKU of
   your choice. Fill in the store text above.
3. Create a Mac App Store provisioning profile for that App ID and download it to
   `swift/Resources/embedded.provisionprofile`. The file is git-ignored.
4. Install two certificates in the login keychain: "Apple Distribution" and "3rd Party Mac
   Developer Installer".
5. Create an App Store Connect API key. Put `AuthKey_<key id>.p8` in
   `~/.appstoreconnect/private_keys`. Note the key ID and the issuer ID.
6. Make sure the tree is committed and clean. Then, from `swift/`:
   ```sh
   export APP_SIGN_IDENTITY="Apple Distribution: <your name> (<team id>)"
   export INSTALLER_SIGN_IDENTITY="3rd Party Mac Developer Installer: <your name> (<team id>)"
   scripts/store.sh          # builds and packages build/Photo Frame-<version>-<build>.pkg
   ```
   Check that `codesign -d --entitlements :- "build/Photo Frame.app"` lists the sandbox keys.
7. Upload with `ASC_KEY_ID=<key id> ASC_ISSUER_ID=<issuer id> scripts/store.sh --upload`. This
   also tags the commit `v<version>-<build>`. Tags are not pushed.
8. In App Store Connect, upload the 1024 by 1024 app icon (export the 512 by 512 at 2x image from
   `swift/Resources/PhotoFrame.icns` as a PNG), at least one screenshot at a size App Store Connect
   accepts, and the age rating questionnaire (no content to rate).
9. Choose the build, then submit for review.
