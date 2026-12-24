# Validation — 24 December 2026

## Completed in the editing environment

- Downloaded your saved `PhoneScanner-Studio-0.8.0.zip` and read its receiver source
  and protocol. The iPhone implementation uses `/scan?code=`, the welcome message,
  JSON barcode/format/timestamp/messageId fields and ack/error responses from it.
- Built the actual Foundation-only Swift core with Swift 6.0.1 on Linux, in Swift 5
  language mode. **16 XCTest cases passed, zero failures.** No tests were mocked by
  translating the Swift logic into another language.
- Parsed all application Swift sources with the Swift compiler's syntax parser.
- Parsed the generated OpenStep Xcode project with an independent parser, checked
  project references, shared-scheme/workspace XML, resource plists and workflow YAML.
- Checked app icon dimensions, PNG format, no alpha channel, camera/local-network
  permissions and the privacy manifest using `scripts/validate_project.py`.
- Python helper scripts compile and the Mac build script passes shell syntax checking.

The Linux compiler installation needed the bundled LLVM linker. The test command was:

```text
swift test --package-path ios-app -Xmanifest -use-ld=lld -Xswiftc -use-ld=lld
```

On a normal Mac/Xcode installation use simply `swift test --package-path ios-app`.

## Test coverage

1. Existing PC QR URL to WebSocket URL.
2. Manual pairing normalization.
3. Custom pairing scheme and default port.
4. Invalid QR paths, codes, ports, duplicate query keys and remote destinations.
5. Private address and local hostname boundaries.
6. Only one pending scan.
7. Exact outbound protocol fields and UTC timestamp.
8. Message ID acknowledgement correlation.
9. Legacy acknowledgement barcode matching.
10. Five-second deadline and ignored late receipt.
11. Receipt deadline even when the timer runs late.
12. Disconnect/restart recovery without replay.
13. Receiver rejection text and status.
14. Empty/control-character/UTF-16-length validation.
15. 200-record limit and clear behavior while waiting.
16. CSV quotation and spreadsheet formula protection.

## Not yet validated

**No Xcode app build, iOS SDK type checking, native UI execution, camera test,
real Windows connection test, signed IPA, TestFlight upload or App Store submission
has been completed.** The GitHub workflows are ready to be run, not evidence that
an Apple build has already succeeded. Syntax parsing and core tests do not establish
that UIKit/SwiftUI/AVFoundation code compiles or operates correctly on a device.

## Device acceptance checks before operational use

- [ ] Compile simulator and physical iPhone targets with the included cloud workflow.
- [ ] Sign and install on a supported real iPhone (iOS 17+).
- [ ] Deny camera permission, see guidance, enable it in Settings and return.
- [ ] Deny Local Network permission; re-enable and reconnect successfully.
- [ ] Pair using the current Windows QR and each manual-entry option.
- [ ] Verify QR, Code 128 shipment labels, EAN/UPC and the other required formats.
- [ ] Confirm a barcode outside the target does not send.
- [ ] Hold one barcode in view: exactly one scan is sent for each press.
- [ ] Verify History only, Clipboard and keyboard output using the PC's own settings.
- [ ] Restart the PC receiver and pair with its regenerated code.
- [ ] Disconnect Wi-Fi during a send: show Unconfirmed; verify no automatic resend.
- [ ] Lock/switch apps and return: reconnect while leaving scanning paused.
- [ ] Confirm no duplicate send on reconnect or when an old receipt arrives late.
- [ ] Check flashlight, haptic setting, keep-awake toggle, large text and dark mode.
- [ ] Search/copy/export history, restart the app, clear history and forget the PC.
- [ ] Confirm the receiver's trial/activation errors remain visible and unchanged.

## Compatibility limits

This first iPhone version targets the existing local IPv4 Windows receiver. It does
not add Bluetooth, USB, internet relay, background scanning, multi-PC sessions,
continuous scanning or a Windows receiver rebuild. Its scan data is sent only after
the user presses Scan once. Software changes cannot establish exactly-once delivery
with the existing receiver; missing receipts always require checking the PC.
