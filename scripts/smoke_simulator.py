"""Launch the built app on a clean hosted iPhone simulator and capture its first screen."""
import json
import plistlib
import subprocess
import time
from pathlib import Path

app = Path("build/ScannerStudio.app").resolve()

def sim(*args, timeout=180):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True, timeout=timeout).strip()

devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
choices = []
for runtime, phones in devices.items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(i) for i in runtime.split(".iOS-")[-1].split("-") if i.isdigit())
    if not version or version[0] not in (17, 18):
        continue
    for phone in phones:
        if phone["name"].startswith("iPhone") and phone.get("isAvailable", True):
            choices.append((version, phone["name"], phone["udid"]))
if not choices:
    raise SystemExit("No iPhone simulator for Xcode 16.4 was found.")
version, name, udid = max(choices)
print("Testing", name, "with iOS", ".".join(map(str, version)), flush=True)
bundle = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]
# A cold simulator can take several minutes to run its first data migration.
subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], timeout=720, check=True)
print("Installing", bundle, flush=True)
sim("install", udid, str(app))
launch = sim("launch", udid, bundle)
print("Launched", launch, flush=True)
pid = int(launch.rsplit(":", 1)[-1].strip())
# Give SpringBoard and SwiftUI time to finish the very first launch.
time.sleep(12)
running = sim("spawn", udid, "launchctl", "list")
if not any(row.split() and row.split()[0] == str(pid) and bundle in row
           for row in running.splitlines()):
    raise SystemExit("The app exited before the first screen could be captured.")
sim("io", udid, "screenshot", "build/ScannerStudio.png")
print("Simulator launch passed for", bundle, flush=True)
