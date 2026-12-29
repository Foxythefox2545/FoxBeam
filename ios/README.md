# FoxBeam for iOS

FoxBeam's iOS app is configured for **iOS 13.0 and newer**.

## Current prototype

- SwiftUI interface with the FoxBeam dark/cyan theme.
- Nearby Apple-device discovery using Multipeer Connectivity.
- Connection invitations require the receiving user to accept.
- Encrypted Multipeer Connectivity sessions.
- Pick a document and send it to a connected iPhone/iPad.
- Received files are saved in the app's Documents folder and can be shared from the app.

## Build with Xcode

1. On a Mac, install Xcode and XcodeGen.
2. In Terminal, go to the repository's `ios` folder.
3. Run `xcodegen generate`.
4. Open `FoxBeam.xcodeproj` in Xcode.
5. Select the FoxBeam target, set your own signing team and a unique bundle identifier, then build to an iPhone or iPad.

The GitHub Actions workflow also builds an unsigned iOS Simulator app to check compilation. An unsigned simulator build is **not** an installable iPhone IPA.

## Important limitations

- This prototype currently shares between Apple devices running FoxBeam. Apple's Multipeer Connectivity is not compatible with Android.
- Android ↔ iPhone transfer still needs the shared cross-platform Wi-Fi transport.
- iOS does not allow third-party apps to draw a persistent overlay above other apps. FoxBeam uses normal in-app screens on iOS.
- Keep FoxBeam open during discovery and transfers. iOS controls background Bluetooth and nearby discovery.
- No iOS build has been signed or tested on a physical iPhone yet.
