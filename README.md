# Horizon

An offline-first, high-resolution music player for iPhone and iPad.

Horizon is built as an unsigned `.ipa` for sideloading with AltStore, SideStore, Sideloadly, or TrollStore. The project is developed in phases; Phase 1 contains the project setup, GitHub Actions unsigned build pipeline, design-system tokens, and a minimal app shell.

## Requirements

- iOS 17.0 or newer (iPhone and iPad)
- Xcode with the iOS 17 SDK or newer
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- No Apple Developer account is required to download the unsigned build from GitHub Actions.

## Get the unsigned IPA

Every push to `main` runs the **Build unsigned IPA** workflow.

1. Open the repository's **Actions** tab.
2. Select the latest **Build unsigned IPA** run on `main`.
3. Download the **Horizon-unsigned-ipa** artifact.
4. Unzip the downloaded artifact to get `dist/Horizon-unsigned.ipa`.

The workflow runs the unit tests, builds the app for `iphoneos` with code signing disabled, packages `Payload/Horizon.app` into `Horizon-unsigned.ipa`, verifies the archive, and uploads the IPA plus its SHA-256 checksum. It expires after 14 days.

## Build locally

```bash
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild test \
  -project Horizon.xcodeproj \
  -scheme Horizon \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO
```

To produce an unsigned device build locally:

```bash
xcodebuild build \
  -project Horizon.xcodeproj \
  -scheme Horizon \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_IDENTITY=""

mkdir -p Payload
ditto build/DerivedData/Build/Products/Release-iphoneos/Horizon.app Payload/Horizon.app
zip -qry Horizon-unsigned.ipa Payload
rm -rf Payload
```

## Sideloading

Pick the tool that matches your setup. All of them re-sign the unsigned IPA with your own certificate or Apple ID, so the bundle identifier may change on install. Horizon always reads its identifier from `Bundle.main` and never compares it against a hardcoded value.

### AltStore

1. Install AltServer on a Mac or Windows PC and install AltStore on your iPhone/iPad.
2. Connect the device to the same Wi-Fi network as AltServer.
3. In AltStore, tap **My Apps** → **+** and choose `Horizon-unsigned.ipa`.
4. Enter your Apple ID when prompted. Free Apple IDs sign apps for 7 days; refresh from AltStore before expiry.

### SideStore

1. Set up SideStore and its pairing file on your device.
2. Open SideStore → **My Apps** → **+** and select `Horizon-unsigned.ipa`.
3. SideStore signs the app on-device. Refresh before the 7-day free-certificate expiry.

### Sideloadly

1. Install Sideloadly on a Mac or Windows PC and connect your iPhone/iPad.
2. Drag `Horizon-unsigned.ipa` into Sideloadly.
3. Enter your Apple ID and let Sideloadly sign and install the app.

### TrollStore

On supported iOS versions where TrollStore is installed, open TrollStore → **+** and choose `Horizon-unsigned.ipa`. TrollStore installs it permanently without a 7-day expiry.

## Known Phase 1 limits

- The library is intentionally empty. Import, playback, and the rest of the feature set arrive in later phases.
- There is no app extension, App Group, CloudKit, push notification, or paid entitlement in the core target.
- The custom app icon asset slot is ready; the final icon art is added separately.
- Code signing is intentionally disabled in CI. The produced IPA will not install on a stock device until re-signed by one of the tools above.
