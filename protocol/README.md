# FoxBeam protocol (draft)

- BLE advertises a short-lived random session identifier, never personal names or file metadata.
- Pairing requires explicit user action on both devices.
- File data travels over a Wi-Fi/local-network channel, not BLE.
- Every incoming transfer must be accepted or declined.

## Cross-platform requirements
Apple Multipeer Connectivity is Apple-only and cannot directly connect to Android. The production protocol must use an interoperable authenticated local-network transport, with QR pairing as a fallback. Use short-lived cryptographic tokens, challenge-response authentication, encrypted transport, file-size limits, safe filenames, and SHA-256 integrity verification. Never trust BLE names or unverified QR payloads.