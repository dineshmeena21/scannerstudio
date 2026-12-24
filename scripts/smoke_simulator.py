"""Launch the built app on a clean hosted iPhone simulator and capture its first screen."""
import json
import plistlib
import subprocess
import time
from pathlib import Path

app = Path("build/simulator/Build/Products/Debug-iphonesimulator/ScannerStudio.app").resolve()
bundle = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]

def sim(*args, timeout=90):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True, timeout=timeout).strip()

devices = json.loads(sim("list", "devices", "available", "-j"))["devices"]
choices = []
for runtime, phones in devices.items():
    if ".iOS-" not in runtime:
        continue
    version = tuple(int(i) for i in runtime.split(".iOS-")[-1].split("-") if i.isdigit())
    if not version or version[0] < 17:
        continue
    for phone in phones:
        if phone["name"].startswith("iPhone") and phone.get("isAvailable", True):
            choices.append((version, phone["name"], phone["udid"]))
if not choices:
    raise SystemExit("No iPhone simulator with iOS 17 or newer was found.")
version, name, udid = max(choices)
print("Testing", name, "with iOS", ".".join(map(str, version)), flush=True)
sim("bootstatus", udid, "-b", timeout=240)
sim("install", udid, str(app))
launch = sim("launch", udid, bundle)
pid = int(launch.rsplit(":", 1)[-1].strip())
# Give SpringBoard and SwiftUI time to finish the very first launch.
time.sleep(6)
running = sim("spawn", udid, "launchctl", "list")
if not any(row.split() and row.split()[0] == str(pid) and bundle in row
           for row in running.splitlines()):
    raise SystemExit("The app exited before the first screen could be captured.")
sim("io", udid, "screenshot", "build/ScannerStudio.png")
print("Simulator launch passed for", bundle, flush=True)
