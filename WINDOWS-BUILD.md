# Build from Windows using a hosted Mac

You do not need to own a Mac for the cloud build. You need a GitHub account and a
repository with Actions enabled. Actions usage is subject to your account's minutes
and billing settings. Check those settings before starting a hosted Mac job.

## 1. Open the build

Open [iPhone build checks](https://github.com/dineshmeena21/scannerstudio/actions/workflows/ios-build.yml).
GitHub starts this check automatically when the application files change. You can
also choose **Run workflow** in the Actions tab. The build runs on a hosted Mac.

## 2. Compile and download build artifacts

1. Open your repository in a browser → **Actions → iPhone build checks**.
2. Select **Run workflow** if it did not start automatically.
3. Open the run. Wait for the test and both compilation steps to pass.
4. Download `ScannerStudio-compiled-apps-UNSIGNED` from **Artifacts**.

Inside are `ScannerStudio-Simulator.zip` and `ScannerStudio-iPhone-UNSIGNED.zip`.
The first is for Apple's simulator on a Mac. The second is an unsigned physical
iPhone `.app`, intended for further signing. **Neither installs directly on an iPhone.**

If a step fails, keep the log and fix the failure before treating the build as ready.
The simulator smoke test also saves a screenshot under ScannerStudio-iPhone-first-screen.

## 3. Produce a signed IPA when your Apple signing is ready

This optional workflow requires an existing Apple development/distribution identity
and a provisioning profile appropriate to your distribution method. For TestFlight,
use your enrolled Apple Developer account, an explicit registered App ID, an Apple
Distribution certificate with its private key, and an App Store provisioning profile.
Your bundle ID must match the profile. Windows users can manage the account in the
browser, but this package does not create an Apple account or signing identity.

For signing, copy the project into a private repository. Copy the template
`scripts/ios-signed-ipa.yml.example` to `.github/workflows/ios-signed-ipa.yml` there.
This keeps signed builds and device provisioning details out of public artifacts.
In that private repository, open **Settings → Secrets and variables → Actions**.
Add these encrypted repository secrets:

| Secret | Value |
| --- | --- |
| `APPLE_CERTIFICATE_P12_BASE64` | Base64 of your signing `.p12`, including the private key |
| `APPLE_CERTIFICATE_PASSWORD` | Password protecting that `.p12` |
| `APPLE_PROFILE_BASE64` | Base64 of the matching `.mobileprovision` file |

To copy a file's Base64 on your own Windows computer, use PowerShell:

```powershell
$signingFile = 'C:\path\to\your-certificate.p12'
[Convert]::ToBase64String([IO.File]::ReadAllBytes($signingFile)) | Set-Clipboard
```

Paste into the corresponding repository secret, then repeat with the profile file.
Do not paste private keys or passwords into chat or commit them to the repository.
The workflow imports them into a temporary runner keychain and cleans up after itself.

Then open **Actions → Signed iPhone IPA → Run workflow**, enter your bundle ID and
choose the method matching the profile:

| Method | Intended use |
| --- | --- |
| `app-store-connect` | App Store / TestFlight export; upload is a separate step |
| `release-testing` | Ad hoc distribution to devices registered in the profile |
| `debugging` | Development distribution to devices registered in the profile |

Download `ScannerStudio-signed-IPA` after a successful run. This workflow only builds
and exports. It does not publish to the App Store, upload to TestFlight, or invite
testers. TestFlight distribution needs an App Store Connect app record and upload
using Apple's supported tooling or API, which can also run on a hosted Mac. Verify
Apple's current Xcode/SDK upload minimum before using the build for distribution.

If you do not have signing assets yet, stop after the unsigned build. A source ZIP
or a renamed APK cannot become an installable iPhone app without the Apple build and
signing steps. Android signing keys are not usable for iOS.

## 4. First real-device test

After a correctly signed build is installed, allow Camera and Local Network, pair
to the PC and send a harmless test barcode into a blank text document. Verify the
actual PC result before using shipment data. Follow `VALIDATION.md` for the remaining
connection and lifecycle checks.

## Official references

- [GitHub hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
- [Run an app on an Apple device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
- [Distribute to development devices](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices)
- [Upload builds to App Store Connect](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds)
