#!/usr/bin/env python3
"""Write an AltStore source (apps.json format) for one built IPA.

Used by the release job:
  python3 scripts/make_altstore_source.py --ipa LiftHouse.ipa --version 1.0.0 \
      --build 42 --repo IStoleThis/LiftHouse --tag build-42 > altstore-source.json

Add this to AltStore (Browse > Sources > +):
  https://github.com/<owner>/<repo>/releases/latest/download/altstore-source.json
"""
import argparse
import json
import os
from datetime import datetime, timezone

BUNDLE_ID = "io.github.istolethis.lifthouse"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--repo", required=True, help="owner/name")
    parser.add_argument("--tag", required=True)
    parser.add_argument("--notes", default="Built automatically from the latest commit on main.")
    parser.add_argument("--screenshots", action="store_true", help="link the CI screenshots branch")
    args = parser.parse_args()

    owner = args.repo.split("/")[0]
    raw = f"https://raw.githubusercontent.com/{args.repo}/main"
    icon = f"{raw}/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    download = f"https://github.com/{args.repo}/releases/download/{args.tag}/LiftHouse.ipa"
    shots_base = f"https://raw.githubusercontent.com/{args.repo}/screenshots"
    screenshots = [f"{shots_base}/{name}.png" for name in ("today", "workout", "meals", "groceries", "program")] if args.screenshots else []
    description = (
        "Short home workouts built from your one-rep maxes, bodyweight reps and equipment, "
        "with a 4-week wave, automatic deloads and daily reminders. Plus calorie and protein "
        "targets per meal, a weekly meal plan scaled for your household, a grocery list and a budget."
    )

    source = {
        "name": "LiftHouse",
        "identifier": f"io.github.{owner.lower()}.lifthouse.source",
        "subtitle": "Home workouts + household meal plans",
        "description": description,
        "iconURL": icon,
        "website": f"https://github.com/{args.repo}",
        "tintColor": "#F26B1D",
        "apps": [
            {
                "name": "LiftHouse",
                "bundleIdentifier": BUNDLE_ID,
                "developerName": owner,
                "subtitle": "Workouts, meals, groceries",
                "localizedDescription": description,
                "iconURL": icon,
                "tintColor": "#F26B1D",
                "category": "lifestyle",
                "screenshots": screenshots,
                "versions": [
                    {
                        "version": args.version,
                        "buildVersion": str(args.build),
                        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        "localizedDescription": args.notes,
                        "downloadURL": download,
                        "size": os.path.getsize(args.ipa),
                        "minOSVersion": "16.0",
                    }
                ],
                "appPermissions": {"entitlements": [], "privacy": {}},
            }
        ],
        "news": [],
    }
    print(json.dumps(source, indent=2))


if __name__ == "__main__":
    main()
