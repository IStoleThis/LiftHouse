#!/usr/bin/env python3
"""Pick an available iPhone simulator UDID from `xcrun simctl list devices available -j` on stdin.

Prefers a non-Max "Pro" iPhone on the newest iOS runtime.
"""
import json
import re
import sys


def runtime_version(key: str) -> list:
    match = re.search(r"iOS-([\d-]+)$", key)
    return [int(part) for part in match.group(1).split("-")] if match else [0]


def main() -> None:
    devices = json.load(sys.stdin)["devices"]
    runtimes = sorted((key for key in devices if ".iOS-" in key), key=runtime_version, reverse=True)
    for runtime in runtimes:
        phones = [d for d in devices[runtime] if d.get("isAvailable", True) and d["name"].startswith("iPhone")]
        preferred = [d for d in phones if "Pro" in d["name"] and "Max" not in d["name"]]
        for device in preferred + phones:
            print(device["udid"])
            return
    sys.exit("No iPhone simulator available")


if __name__ == "__main__":
    main()
