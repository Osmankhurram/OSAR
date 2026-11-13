#!/usr/bin/env python3
"""Before committing: ensure local credential values are not in staged source or assets."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=root).decode().split("\0")
secrets = []
for config in [root / ".env", root / "ios/Config.local.xcconfig"]:
    if config.exists():
        for line in config.read_text().splitlines():
            if "=" in line and not line.lstrip().startswith(("#", "//")):
                key, value = line.split("=", 1)
                if any(word in key.lower() for word in ["api", "secret", "token", "password", "private_key"]):
                    value = value.strip().strip("\"'")
                    if len(value) > 12:
                        secrets.append(value.encode())
failures = []
for name in filter(None, tracked):
    path = root / name
    if name == ".env" or name.endswith((".p8", ".p12", "Config.local.xcconfig")):
        failures.append(name)
    elif path.is_file():
        data = path.read_bytes()
        if any(secret in data for secret in secrets):
            failures.append(name)
if failures:
    print("Credential material found in tracked files: " + ", ".join(failures))
    sys.exit(1)
print(f"Checked {len(list(filter(None, tracked)))} tracked files; no local credential values found.")
