# Scanner Studio for iPhone — 0.9.0 source preview

Native SwiftUI iPhone companion for your existing Scanner Studio Windows receiver.
Target: iPhone running iOS 17 or later. No third-party app dependencies.

**This package contains the iPhone source project, not an installable IPA.**
The protocol/core module was compiled and all 16 automated Swift tests passed.
All app Swift files passed syntax parsing. The complete iOS app has not yet been
compiled with Xcode or tested on an iPhone. See `VALIDATION.md` for the exact scope.

## You use Windows

Start with **WINDOWS-BUILD.md**. The included GitHub Actions workflow runs Xcode
on a hosted Mac and produces a simulator app and an unsigned iPhone app. The signing workflow is included as a template for use in a private repository with
your own Apple certificate and matching provisioning profile.

Neither an unsigned `.app` nor this source ZIP can be installed on an iPhone.
An App Store distribution IPA is uploaded for TestFlight/App Store distribution;
it is not installed by tapping the file. A development/ad hoc IPA only works on
devices included in its provisioning profile.

## Implemented

- Four native screens: Connect, Scan, History and Settings.
- Scan the existing PC pairing QR; manual IP/port/code or pairing-link entry.
- Native back camera, flashlight, barcode filters, square/rectangle scan target.
- One scan per press; one pending message at a time; pause immediately on detection.
- UUID-correlated PC receipts and a five-second receipt timeout.
- Received / Rejected / Unconfirmed history statuses, with accurate output caveats.
- Automatic foreground reconnection with bounded backoff; no queue or replay.
- Keep screen awake on Scan, optional haptic feedback, explicit copy and CSV export.
- Last 200 attempts stored on the iPhone; pairing credentials in its Keychain.
- Remember successful pairing, disconnect, reconnect and forget-PC controls.
- App icon, camera/local-network permission text, privacy manifest and shared Xcode scheme.

Formats: QR, Code 128, Code 39, Code 93, EAN-13/UPC-A, EAN-8, UPC-E, Codabar,
ITF, Data Matrix, PDF417 and Aztec, subject to the camera's available metadata types.
UPC-A is reported by AVFoundation as EAN-13 with a leading zero, which is preserved.
Code 128 A/B/C are not separately enforced. These hardware paths need device validation.

## Connect to the PC after installing the signed app

1. Open your existing Scanner Studio Windows receiver. Start its trial or activate
   it if it asks; the iPhone companion uses the same existing receiver requirements.
2. Connect the iPhone and PC to the same trusted Wi-Fi network.
3. PC: open **Connect**. iPhone: **Connect → Scan PC pairing QR**.
4. Allow **Camera** and **Local Network** access.
5. Wait for **Connected**, then choose **Open scanner → Scan once**.
6. On the PC, select your output mode and focus the desired field before scanning.

The Windows receiver is not modified by this package. Its normal endpoint is
`ws://<pc-ip>:17891/scan?code=<pairing-code>`. A restart can change the pairing code;
scan the new PC QR when needed. IPv4 private/link-local addresses, local computer
names and `.local` names are supported. IPv6 and public/enterprise DNS pairing are
not implemented in this initial iPhone version.

## Delivery behavior and privacy

A receipt confirms arrival at the PC receiver, not successful typing, clipboard
output or a saved PC record. For **Unconfirmed**, inspect the PC before scanning
again. Automatic reconnection never replays data. Legacy receivers without message
IDs can match one pending barcode; after a timeout, uncorrelated replies are ignored
until reconnection so a late receipt cannot confirm the next identical barcode.

The existing receiver uses unencrypted local Wi-Fi traffic. Use a trusted private
network and do not expose its port to the internet. The app has no analytics or
automatic cloud upload. CSV exports go wherever you explicitly save/share them.
Settings use app-local preferences. Pairing uses a device-only, unlocked Keychain
item. Scan history uses iOS file protection and is excluded from backup. Clearing
history does not delete previous CSV exports or PC history. App interruptions stop
the camera and connection; only foreground operation is supported.

## Mac build option

Open `ios-app/ScannerStudio.xcodeproj` in Xcode 16 or newer with an iOS 17+ SDK.
For a real iPhone, choose a unique bundle ID and your own Team in Signing &
Capabilities, then select the device and run. For simulator/unsigned build checks,
run `bash Build-iPhone.command`. No package manager or project generator is required.

`swift test --package-path ios-app` runs the Foundation-only protocol tests.
`python3 scripts/validate_project.py` checks the project resources without Xcode.
`scripts/generate_project.py` is included only for maintainers who add/remove files.

The simulator cannot validate real camera detection or the complete PC workflow.
Complete the device checks in `VALIDATION.md` before relying on shipment entry.

## Package layout

| Path | Purpose |
| --- | --- |
| `ios-app/ScannerStudio.xcodeproj` | Open directly in Xcode |
| `ios-app/ScannerStudio` | Native application and protocol source |
| `ios-app/Tests` | Swift core tests |
| `.github/workflows/ios-build.yml` | Hosted Mac compile checks and unsigned artifacts |
| `scripts/ios-signed-ipa.yml.example` | Optional signed IPA export using your Apple assets |
| `WINDOWS-BUILD.md` | Windows-only setup and artifact instructions |
| `VALIDATION.md` | Completed checks and remaining device tests |
| `PC-PROTOCOL.md` | Protocol from your existing project |

No Apple signing keys, Windows/Android private publisher assets, account credentials,
or existing user scan records are included.
