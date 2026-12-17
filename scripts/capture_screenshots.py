#!/usr/bin/env python3
"""Capture the real Debug app UI on a booted iPhone simulator, without seeded results."""
import argparse
import subprocess
import time
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--device", required=True, help="Booted simulator UDID")
parser.add_argument("--bundle", default="com.comboflow.app")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
destination = root / "output/screenshots"
destination.mkdir(parents=True, exist_ok=True)
screens = [("01-home", None), ("02-library", "--screen-library"), ("03-technique", "--screen-detail"), ("04-log", "--screen-log"), ("05-settings", "--screen-settings"), ("06-paywall", "--screen-paywall")]
subprocess.run(["xcrun", "simctl", "status_bar", args.device, "override", "--time", "9:41", "--batteryState", "charged", "--batteryLevel", "100"], check=True)
for name, argument in screens:
    command = ["xcrun", "simctl", "launch", "--terminate-running-process", args.device, args.bundle]
    if argument:
        command.append(argument)
    subprocess.run(command, check=True)
    time.sleep(6)
    subprocess.run(["xcrun", "simctl", "io", args.device, "screenshot", str(destination / (name + ".png"))], check=True)
print("Inspect every capture before publishing. The unconfigured paywall is a development preview.")
