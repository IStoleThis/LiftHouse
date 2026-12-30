# LiftHouse

Short home workouts that adapt to you, plus meal plans, a grocery list and a budget for your whole household. SwiftUI app for iOS 16+, built as an **unsigned IPA on GitHub Actions** (no Mac needed) and sideloaded.

<img src="App/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="LiftHouse icon">

<p>
<img src="https://raw.githubusercontent.com/IStoleThis/LiftHouse/screenshots/today.png" width="19%" alt="Today">
<img src="https://raw.githubusercontent.com/IStoleThis/LiftHouse/screenshots/workout.png" width="19%" alt="Workout">
<img src="https://raw.githubusercontent.com/IStoleThis/LiftHouse/screenshots/meals.png" width="19%" alt="Meals">
<img src="https://raw.githubusercontent.com/IStoleThis/LiftHouse/screenshots/groceries.png" width="19%" alt="Groceries">
<img src="https://raw.githubusercontent.com/IStoleThis/LiftHouse/screenshots/program.png" width="19%" alt="Program">
</p>

Screenshots are captured in the iOS Simulator by CI on every push (sample data).

## Install

**AltStore source (auto-updates):** in AltStore, Browse > Sources > + and add

```
https://github.com/IStoleThis/LiftHouse/releases/latest/download/altstore-source.json
```

**Or grab the IPA:** download `LiftHouse.ipa` from the [latest release](https://github.com/IStoleThis/LiftHouse/releases/latest) (or the `LiftHouse-unsigned-ipa` artifact of any Actions run) and sideload it with AltStore, Sideloadly or Impactor. They re-sign it with your Apple ID.

Every push to `main` runs the tests, builds a new IPA and publishes a release, so the AltStore source always points at the newest build.

## What it does

**Setup:** your body stats and goal (cut / maintain / bulk), one-rep maxes (or estimate them from any set: weight × reps), max pull-ups, push-ups, sit-ups and bodyweight squats, your equipment, training days, session length, reminder time, household size and weekly grocery budget.

**Workouts**
- Choose **Strength training** or **Calisthenics only** during setup or later in Me → Training. Strength keeps the existing 4-week lifting program; calisthenics generates bodyweight-only sessions with push, pull, legs and core work, beginner-friendly variations, ability-based rep targets, rest periods and a deload week.
- 2-5 training days a week (full body or upper/lower); the other days are 15-minute recovery days (walk + mobility).
- Main lifts run on a 4-week wave from a training max (90% of your 1RM): 5s, 3s, 5-3-1, then a deload week. The last set of each heavy day is "as many good reps as you can"; those reps raise your training maxes after each cycle (or drop them 10% if you missed reps).
- Sessions are trimmed to fit your time (20/30/45/60 min). Supersets keep them short. A **quick version** (main lift + one superset, ~15 min) is one tap away for busy days.
- Anti-burnout: deload every 4th week, the program waits for you instead of skipping missed days, two "too much" ratings in a row lighten the next session ~10%, and coming back after 10+ days eases you in.
- In strength mode, bodyweight work scales with you: pull-up negatives → clusters → pull-ups → weighted; incline → push-ups → ring push-ups; dead bugs → hanging knee raises → leg raises and ring fallouts. Fixed kettlebell/dumbbell work progresses by reps.
- Calisthenics-only mode never assigns external weights; pull-up bar and rings are optional bodyweight-training tools, with floor-based alternatives when they're unavailable.
- No rack? Squats become goblet + split squats and bench days use the floor press. No barbell at all also works.
- **Switch it up:** tap a day on Today or Program to do a different workout, move a workout to a rest day, just rest, or add a workout. Workouts trade places, so nothing in the program gets skipped, and your weekly schedule stays as it was.
- Guided player: warm-up sets, plate math per side, rest timer (with a notification if you leave the app), per-exercise form cues, and a quick "how did that feel?" at the end.

**Daily reminders:** local notifications that say what today is ("Lower A: Squat focus, about 30 min"), optional recovery-day nudges and a weekly grocery-day reminder. They work in sideloaded apps (no push entitlement needed).

**Meals**
- Calorie target from Mifflin-St Jeor × activity, adjusted for your goal (cut ≈ −20%, bulk ≈ +10%), with protein from a reference weight (2.2 g/kg cutting, 1.8 g/kg otherwise).
- Split into breakfast / lunch / dinner (+ optional snack) targets, each with calories and protein.
- A 7-day plan from 45 cheap, high-protein recipes plus your own. Your portion is sized to your target; everyone else gets standard servings (kids ≈ 60%). Choose which meals you cook for the household, and optionally make lunch from last night's leftovers.
- Tap ⇄ on any meal to trade it with another day, pick from a ranked list, search every recipe, or use one recipe for the rest of the week. Meals you picked stay put when the plan updates; a new plan is made each week on your shopping day.
- **Your own recipes:** add one from scratch or start from a built-in recipe. Pick ingredients from the list or add your own with a price and nutrition, enter amounts the way you cook (cups, ounces, pieces), and let the app work out calories and cost or type them in. Your recipes are planned, scaled and put on the grocery list like the rest.

**Groceries & budget**
- One list for the week, by aisle, with amounts, package counts and prices. Check items off, swipe "Have it" to drop them from the total, share the list as text.
- Set a weekly budget: the planner swaps in cheaper meals until the week fits. Prices default to U.S. averages (BLS, Nov 2026, where published) and are editable per item.

## Build

Everything builds on GitHub's runners:

- `core-tests` (Ubuntu): validates the recipe data and runs the Swift unit tests for all the logic (program generator, progression, nutrition, meal planner, shopping list).
- `ios` (macOS): generates the Xcode project with XcodeGen, builds with code signing turned off and zips `Payload/LiftHouse.app` into `LiftHouse.ipa`. Then it builds for the iOS Simulator, launches the app (fresh install, then with sample data), fails if it crashes on launch, and pushes a screenshot of each screen to the `screenshots` branch.
- `release` (main only): publishes the IPA and `altstore-source.json` as a GitHub release.

Locally on Linux you can run `python3 scripts/validate_foods.py`, and `swift test` if you have a Swift toolchain.

To bump the version, change `APP_VERSION` in `.github/workflows/build.yml` (the build number is the Actions run number).

The iOS job runs on GitHub's `macos-15-intel` runner by default, because the Apple Silicon (`macos-latest`) pool was often too busy to start jobs. It picks the newest Xcode installed, so builds still use the iOS 26 SDK. To switch, set a repository variable `MACOS_RUNNER` (for example `macos-latest`), or pick a runner when you run the workflow manually (Actions > Build > Run workflow). GitHub supports the Intel image until August 2027.

## Project layout

```
App/                      SwiftUI app (views, store, notifications, assets)
Sources/LiftHouseCore/    Platform-free logic + foods.json (ingredients, prices, recipes)
Tests/LiftHouseCoreTests/ Unit tests (run on Linux)
project.yml               XcodeGen spec for the iOS target
scripts/                  Data validator, AltStore source generator, icon generator
```

Add or edit the built-in recipes in `Sources/LiftHouseCore/Resources/foods.json` (quantities are per serving; nutrition and cost are computed from the ingredients), then run the validator.

## Disclaimer

General fitness and nutrition guidance, not medical advice. Check with a doctor before starting if you have a health condition or injury, or are pregnant.
