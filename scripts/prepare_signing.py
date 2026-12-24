#!/usr/bin/env python3
"""Use only in an ephemeral macOS CI runner. Never prints secret material."""
from pathlib import Path
import base64
import os
import plistlib
import re
import secrets
import subprocess
import sys

temporary = Path(os.environ['RUNNER_TEMP'])
keychain = temporary / 'scanner-signing.keychain-db'
certificate = temporary / 'scanner-signing.p12'
profile = temporary / 'scanner-signing.mobileprovision'
installed_paths = [Path.home() / folder / 'ScannerStudio-CI.mobileprovision' for folder in (
    'Library/MobileDevice/Provisioning Profiles',
    'Library/Developer/Xcode/UserData/Provisioning Profiles')]

def run(*args, data=None):
    return subprocess.run(args, input=data, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout

if '--cleanup' in sys.argv:
    if keychain.exists():
        subprocess.run(['security', 'delete-keychain', str(keychain)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for path in [certificate, profile] + installed_paths:
        path.unlink(missing_ok=True)
    print('Temporary signing assets removed.')
    sys.exit(0)

bundle = os.environ['BUNDLE_ID']
if not re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+', bundle):
    raise SystemExit('Invalid bundle ID.')
certificate.write_bytes(base64.b64decode(os.environ['CERTIFICATE_BASE64'], validate=True))
profile.write_bytes(base64.b64decode(os.environ['PROFILE_BASE64'], validate=True))
certificate.chmod(0o600)
profile.chmod(0o600)
profile_info = plistlib.loads(run('security', 'cms', '-D', '-i', str(profile)))
team = profile_info['TeamIdentifier'][0]
identifier = profile_info['Entitlements']['application-identifier']
prefixes = profile_info.get('ApplicationIdentifierPrefix', [team])
if not any(identifier == prefix + '.' + bundle for prefix in prefixes):
    raise SystemExit('Provisioning profile must have an explicit App ID matching the selected bundle ID.')
method = os.environ['EXPORT_METHOD']
if method not in ('app-store-connect', 'release-testing', 'debugging'):
    raise SystemExit('Invalid export method.')
uuid = profile_info['UUID']
if not re.fullmatch(r'[A-Za-z0-9-]+', uuid) or not re.fullmatch(r'[A-Z0-9]+', team):
    raise SystemExit('Invalid provisioning metadata.')
password = secrets.token_urlsafe(32)
run('security', 'create-keychain', '-p', password, str(keychain))
run('security', 'set-keychain-settings', '-lut', '21600', str(keychain))
run('security', 'unlock-keychain', '-p', password, str(keychain))
run('security', 'import', str(certificate), '-P', os.environ.get('CERTIFICATE_PASSWORD', ''), '-A', '-t', 'cert', '-f', 'pkcs12', '-k', str(keychain))
run('security', 'set-key-partition-list', '-S', 'apple-tool:,apple:,codesign:', '-k', password, str(keychain))
# This runner is disposable; make the imported identity discoverable to exportArchive.
run('security', 'list-keychains', '-d', 'user', '-s', str(keychain))
identities = run('security', 'find-identity', '-v', '-p', 'codesigning', str(keychain)).decode()
matches = re.findall(r'\b([0-9A-F]{40})\s+"', identities)
if len(matches) != 1:
    raise SystemExit('The P12 must contain exactly one usable Apple code-signing identity and its private key.')
identity = matches[0]
for installed in installed_paths:
    installed.parent.mkdir(parents=True, exist_ok=True)
    installed.write_bytes(profile.read_bytes())
    installed.chmod(0o600)
options = {'method': method, 'signingStyle': 'manual', 'teamID': team, 'signingCertificate': identity,
           'provisioningProfiles': {bundle: uuid}, 'destination': 'export', 'manageAppVersionAndBuildNumber': False}
Path('build').mkdir(exist_ok=True)
Path('build/ExportOptions.plist').write_bytes(plistlib.dumps(options))
with open(os.environ['GITHUB_ENV'], 'a') as env:
    env.write(f'APPLE_TEAM_ID={team}\nPROFILE_UUID={uuid}\nSIGNING_IDENTITY={identity}\n')
certificate.unlink()
profile.unlink()
print('Apple signing assets prepared. No secrets are included in the build artifact.')
