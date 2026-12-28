# FoxBeam for iOS

Minimum deployment target: iOS 13. Open the source in an Xcode project on macOS, add `FoxBeamApp.swift`, and set the bundle identifier and signing team. This source uses SwiftUI and Multipeer Connectivity for an Apple-to-Apple prototype. Multipeer Connectivity is not interoperable with Android; the shared Wi-Fi protocol is a later milestone.

Required Info.plist usage descriptions for a future BLE implementation: `NSBluetoothAlwaysUsageDescription` (iOS 13+) and, if using local network sockets, the appropriate local-network privacy description and Bonjour service declarations.