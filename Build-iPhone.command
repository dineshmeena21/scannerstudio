#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Xcode is required. On Windows, follow WINDOWS-BUILD.md to build on a hosted Mac."
  exit 1
fi
swift test --package-path ios-app
python3 scripts/validate_project.py
xcodebuild -project ios-app/ScannerStudio.xcodeproj -scheme ScannerStudio \
  -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/simulator CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios-app/ScannerStudio.xcodeproj -scheme ScannerStudio \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/device CODE_SIGNING_ALLOWED=NO build
echo "Compiled simulator and unsigned device apps are in build/. Device installation still requires Apple signing."
