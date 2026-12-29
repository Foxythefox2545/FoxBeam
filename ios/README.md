# FoxBeam for iOS

FoxBeam supports **iOS 15 and newer**.

## Share from other apps

FoxBeam includes an iOS Share Extension. In a supported app, open the system Share Sheet and select **FoxBeam**. The extension copies shared file, image, and video attachments into the FoxBeam shared container. Open FoxBeam, connect to a nearby Apple device, and tap **Send** beside an imported item.

## Current prototype

- SwiftUI app with the dark/cyan FoxBeam theme.
- Nearby Apple-device discovery using Multipeer Connectivity.
- Connection invitations require the receiving user to accept.
- Encrypted Multipeer Connectivity sessions.
- Pick a document and send it to a connected iPhone/iPad.
- Import supported attachments from other apps using the iOS Share Sheet.
- Received files are saved in the app's Documents folder.

## Build

Run `xcodegen generate`, then open `FoxBeam.xcodeproj` in Xcode. Configure signing for both the FoxBeam app and Share Extension targets with an Apple Developer team and the matching App Group entitlement before installing on a physical device.

The GitHub Actions workflow builds an unsigned iOS Simulator app to check compilation. A simulator app is not an installable iPhone IPA.

## Limitations

- This version's nearby transfer uses Apple's Multipeer Connectivity and therefore currently supports Apple-to-Apple transfers only.
- Android-to-iPhone transfer still needs the shared cross-platform Wi-Fi transport.
- iOS does not allow third-party apps to draw a persistent overlay above other apps.
- Keep FoxBeam open during discovery and transfers.
