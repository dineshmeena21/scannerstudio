#!/usr/bin/env python3
"""Portable package checks. This does not replace an Xcode build or device testing."""
from pathlib import Path
import json
import plistlib
import struct
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
ios = root / 'ios-app'
resources = ios / 'ScannerStudio/Resources'
info = plistlib.loads((resources / 'Info.plist').read_bytes())
assert info['NSCameraUsageDescription']
assert info['NSLocalNetworkUsageDescription']
assert info['NSAppTransportSecurity']['NSAllowsLocalNetworking'] is True
assert 'NSAllowsArbitraryLoads' not in info['NSAppTransportSecurity']
assert info['UISupportedInterfaceOrientations'] == ['UIInterfaceOrientationPortrait']
privacy = plistlib.loads((resources / 'PrivacyInfo.xcprivacy').read_bytes())
assert privacy['NSPrivacyTracking'] is False
assert privacy['NSPrivacyAccessedAPITypes'][0]['NSPrivacyAccessedAPITypeReasons'] == ['CA92.1']
project = (ios / 'ScannerStudio.xcodeproj/project.pbxproj').read_text()
for path in (ios / 'ScannerStudio').rglob('*.swift'):
    assert str(path.relative_to(ios)) in project, f'Missing source: {path}'
assert 'PrivacyInfo.xcprivacy' in project
assert 'Assets.xcassets' in project
ET.parse(ios / 'ScannerStudio.xcodeproj/xcshareddata/xcschemes/ScannerStudio.xcscheme')
ET.parse(ios / 'ScannerStudio.xcodeproj/project.xcworkspace/contents.xcworkspacedata')
for asset in (resources / 'Assets.xcassets').rglob('Contents.json'):
    value = json.loads(asset.read_text())
    for image in value.get('images', []):
        if 'filename' in image:
            path = asset.parent / image['filename']
            content = path.read_bytes()
            assert content[:8] == b'\x89PNG\r\n\x1a\n', f'Invalid PNG: {path}'
            width, height = struct.unpack('>II', content[16:24])
            assert (width, height) == (1024, 1024), f'App icon must be 1024x1024: {width}x{height}'
            assert content[25] in (0, 2), 'App icon must have no alpha channel'
for forbidden in ('*.p12', '*.p8', '*.mobileprovision'):
    assert not list(root.rglob(forbidden)), 'Signing material must not be bundled'
print('PASS: sources, project, scheme, permissions, privacy manifest, app icon and credential exclusion')
print('NOT CHECKED HERE: iOS type checking, linking, camera, Local Network prompt, real PC and signing')
