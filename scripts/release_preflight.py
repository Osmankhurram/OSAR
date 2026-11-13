#!/usr/bin/env python3
"""Read-only release gate. Exit 1 while owner configuration is incomplete."""
from pathlib import Path
import plistlib
import re
import sys

root = Path(__file__).resolve().parents[1]
errors = []
manifest = root / "ios/ComboFlow/Resources/PrivacyInfo.xcprivacy"
try:
    data = plistlib.loads(manifest.read_bytes())
    if data.get("NSPrivacyTracking") is not False:
        errors.append("Verify tracking declaration in PrivacyInfo.xcprivacy.")
except Exception:
    errors.append("Missing or invalid privacy manifest.")
for path in sorted((root / "legal").glob("*.html")):
    fields = sorted(set(re.findall(r"\{\{([^}]+)\}\}", path.read_text())))
    if fields:
        errors.append(f"{path.relative_to(root)}: missing {', '.join(fields)}")
for required in ["ios/ComboFlow.xcodeproj/project.pbxproj", "ios/ComboFlow/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json"]:
    if not (root / required).exists():
        errors.append(f"Missing {required}")
if errors:
    print("Release is not ready:")
    for error in errors:
        print(f"- {error}")
    print("Also complete docs/RELEASE_CHECKLIST.md; this script cannot verify live signing, purchase, auth, or deletion services.")
    sys.exit(1)
print("Static preflight passed. Complete the live-service and physical-device gates in docs/RELEASE_CHECKLIST.md.")
