# BOX BOX 🏁

A hydration app for iPhone and Apple Watch, run like a race from the pit wall. Your daily target is
the **race distance**, every drink is a **lap**, drink sizes are **tyre compounds**, and the race engineer
radios you to **box, box** when you fall behind the pace curve. Consistency wins races: chugging 2 L at
21:00 finishes P8, not P1.

Native SwiftUI on iOS 26 / watchOS 26 (built with Xcode 27.2). No accounts, analytics, ads or network
calls. Your data stays on your devices.

![Contact sheet](screenshots/contact-sheet.png)

**Contents:** [Status](#status) · [Install](#install-on-your-iphone-and-apple-watch) ·
[Signing](#signing--capabilities) · [Build & test](#build-and-test) · [Architecture](#how-it-fits-together) ·
[Debug args](#debug-launch-arguments-debug-builds-only) · [Limitations](#known-limitations) ·
[Decisions](#decisions)

---

## Status

Every milestone is built, stretch goals included. Both schemes compile, all 73 unit tests pass, and the
app, widgets and watch run in the simulator. Nothing has run on a real device yet.

| Area | What's there |
|---|---|
| Engine | 33 ml/kg base + ~500 ml/h training by intensity (swims never discounted) + optional heat; override with explanation; ≤ 1 L/h safety rail |
| iPhone | Dashboard (telemetry ring, sectors, ghost pace marker, delta, tyres), undo, timing sheet with edit/delete, telemetry charts, garage, setup, lights-out onboarding, HealthKit water write/edit/delete, Liquid Glass |
| Pit calls | Adaptive 3-day plan (≤ 48 pending), actionable +250/+500/Snooze 20, replanned on every log from any surface, radio-chirp sound, opt-in Time Sensitive, post-workout call |
| Widgets | Home small/medium/large with one-tap buttons, Lock circular/rectangular/inline, StandBy, Control Center/Action button, Live Activity + Dynamic Island, Siri App Shortcuts |
| Watch | Race page, Double Tap logs default tyre, tyre buttons, Digital Crown dial (50 ml detents), 4 complication families, Smart Stack relevance, WatchConnectivity sync, "box, box" haptic |
| Gamification | Race results by pace tracking, F1 points, monthly seasons + ghost cars, streaks with weekly freeze, pit-stop timer, 14 trophies, garage (4 liveries, helmets, voice packs, app icons) |
| Extras | CSV export, accessibility (VoiceOver labels, Dynamic Type, Reduce Motion, contrast-checked liveries) |

**Tested:** `cd BoxBoxKit && swift test` runs 73 tests in about 0.1 s: day rollover at 02:59/03:00, Berlin DST
days, travel time zones, target maths (84 kg → 2.8 L, 2 km swim → 450 ml), pace curve, reminder cadence and
the ≤ 48 cap, scoring (the 21:00 chug finishes **P8**), streak freezes, trophies, merge/dedupe, and 40
concurrent writers losing nothing. A runtime self-test (`-selftest`) in the simulator confirmed the same
notification action delivered on both phone and watch logs once (and a later call that reuses the same ID still logs), 36 pit calls get scheduled, and snooze works.
Phone → watch sync works between paired simulators.

### Needs you

1. **F-Secure blocks freshly built simulator apps.** Every file write inside your home folder stalls ~20 s
   and then fails, so in Xcode's normal simulators Box Box shows a blank screen. I reproduced it with a
   10-line test binary, so it isn't the app. I ran my simulators from `/private/tmp` instead and didn't
   touch your antivirus. **Fix:** exclude `~/Library/Developer/CoreSimulator` in F-Secure. Real devices
   aren't affected.
2. **Free-team capabilities aren't verified.** Apple's capability table wouldn't load for me, so the Free
   flavor requests App Groups + HealthKit on a best guess. Fallback: `SIGNING_FLAVOR: Minimal`.
3. **Needs real hardware:** pit calls reaching the watch with working buttons, Double Tap, crown haptics,
   Health background delivery after a real swim, and the Live Activity on your Lock Screen.

---

## Install on your iPhone and Apple Watch

1. At the top of `project.yml`, set `DEVELOPMENT_TEAM: "3X4Y9XJ746"` (your Personal Team). Leave
   `SIGNING_FLAVOR: Free` (`Paid` if you get a paid membership). Leave `BUNDLE_ID_PREFIX` alone unless
   Xcode says it's taken.
2. `brew install xcodegen` (once), then `xcodegen && open BoxBox.xcodeproj`.
3. iPhone: turn on **Developer Mode** (Settings › Privacy & Security), plug it in, pick it as the run
   destination, choose the **BoxBox** scheme and Run.
4. Watch: turn on Developer Mode on the watch too. The watch app installs with the iPhone app. If it
   doesn't, run the **BoxBoxWatch** scheme with the watch as destination.
5. If Xcode rejects a capability for the Personal Team, set `SIGNING_FLAVOR: Minimal` and run again.
6. First launch: go through onboarding and allow **notifications** (the pit calls) and **Apple Health**.
7. Add widgets: Home Screen, Lock Screen, Control Center (Box, box), the Action button (Settings › Action
   Button › Controls), and a watch face complication or the Smart Stack.

**Free builds expire after 7 days.** Run again from Xcode to renew; your data is kept. Free teams can also
register only 10 App IDs a week and Box Box uses four, so don't churn `BUNDLE_ID_PREFIX`.

---

## Signing & capabilities

`SIGNING_FLAVOR` in `project.yml` picks one of the entitlement sets in `Config/`.

| Capability | What it's for | Paid | Free Personal Team | Flavor | Without it |
|---|---|---|---|---|---|
| App Groups | App, widgets, Control Center, intents share one data file | ✅ | Probably ✅ (verify) | Free, Paid | Falls back to app-private storage; widgets/complications show empty data; Settings shows a warning |
| HealthKit | Write water, read workouts/weight/height/energy | ✅ | Probably ✅ (verify) | Free, Paid | No Health export, no wet races; everything else works |
| HealthKit background delivery | Wake the app when a workout finishes → "wet race" pit call | ✅ | ❌ not requested | Paid | Workouts are picked up next time the app opens or a background refresh runs |
| Time Sensitive Notifications | Opt-in: pit calls break through Focus | ✅ | ❌ not requested | Paid | Toggle does nothing; calls respect Focus |
| iCloud / CloudKit | **Not used.** Watch sync is WatchConnectivity (D5) | — | — | — | — |
| Push Notifications | **Not used.** All notifications are local | — | — | — | — |
| WeatherKit | **Not used.** Heat bump takes a manually entered forecast (D18) | — | — | — | — |

**Developer portal (paid team):** automatic signing creates everything. By hand, register:
- App IDs: `com.jamespan.boxbox`, `.widgets`, `.watchkitapp`, `.watchkitapp.widgets`
- App Group `group.com.jamespan.boxbox`, enabled on all four App IDs
- On `com.jamespan.boxbox`: HealthKit (with Background Delivery) and Time Sensitive Notifications

---

## Build and test

```bash
cd BoxBox
xcodegen                       # generates BoxBox.xcodeproj from project.yml (not committed)
open BoxBox.xcodeproj
cd BoxBoxKit && swift test     # all pure domain logic, runs on the Mac
```

Schemes: **BoxBox** (iPhone app, which embeds the widgets, the watch app and the complications) and
**BoxBoxWatch** (watch app on its own). `tools/screenshots.sh` rebuilds every screenshot from a clean
install, using the simulator set outside `$HOME` in `tools/.sims` (see Needs you › F-Secure).

---

## How it fits together

```
BoxBoxKit/        Pure Swift package: target engine, pace curve, reminder planner, scoring, streaks,
                  trophies, garage, race-engineer copy, ledger + merge. All unit tests live here.
Shared/Core       PitWall: the single log pipeline every surface uses; notifications; debug clock
Shared/UI         Liveries, carbon fibre, telemetry ring, sector bar, tyre badges
Shared/Model      RaceModel (@Observable) for iPhone + watch; demo data
Shared/Sync       WatchLink (WatchConnectivity, both sides)
Shared/Phone      App Intents, widget views, Live Activity views (iPhone app + widget extension)
Shared/Wrist      Complication views (watch app + watch widget extension)
App/              iPhone app: dashboard, timing sheet, telemetry, garage, setup, onboarding, HealthKit
Widgets/          iPhone widget extension: Home/Lock/StandBy, Control Center, Live Activity
Watch/            Watch app: race page, tyres, Digital Crown dial, notification long-look + haptics
WatchWidgets/     Complications + Smart Stack
Config/           Entitlements per signing flavor
tools/            Asset/icon/sound generator, contrast check, screenshot scripts
```

- **One data file, many processes.** A Codable `Ledger` in the App Group, read-modify-written under
  `NSFileCoordinator`. Every drink is a UUID record with a last-writer-wins clock and tombstones, so
  phone↔watch merges never double-count (D2–D4).
- **One pipeline.** App, widget button, Control Center, Siri, notification action and watch all call
  `PitWall.log` → write → replan pit calls → reload widgets → (in-app) sync watch, write Health, update Live Activity.
- **Reminders** are planned up to 3 days ahead from the pace delta (≤ 48 pending) and replanned on every
  change from any surface (D9, D16).

---

## Debug launch arguments (Debug builds only)

| Argument | Effect |
|---|---|
| `-demo` | Seed ~6 weeks of plausible history (replaces local data) |
| `-clock 14:20` | Pretend it's 14:20 today (screenshots); `-realclock` clears it |
| `-tab race\|timing\|telemetry\|garage\|setup` | Start on a tab |
| `-gallery` / `-gallery large` | Render every widget family in-app |
| `-livery neon\|verde\|glacier\|crimson` | Switch livery |
| `-onboarding` | Replay onboarding |
| `-selftest` | Run the real pipeline and write `selftest.json` into the App Group |
| watch: `-page 1\|2`, `-gallery` | Tyre page / crown dial / complication gallery |

Screenshots use demo data and `-clock 14:20`. Widgets and complications are shot from the in-app gallery,
which renders the real widget views, because the simulator can't add widgets from the command line.

---

## Known limitations

- **Watch pit calls are mirrored from the iPhone.** Away from your phone (e.g. at the pool) the watch
  logs fine but won't buzz. The custom "box, box" haptic plays on the long-look / in-app; the first wrist
  tap is the system's.
- **WatchConnectivity only syncs when the devices are near each other.** Offline watch laps queue and arrive later.
- **HealthKit background delivery** is best-effort and needs the Paid flavor. A swim recorded on the watch
  reaches the phone when Health syncs, so the wet-race call can lag the workout.
- **Live Activity** updates whenever the app process runs (every log goes through it). No push server, so
  between logs only the countdown ticks.
- **Heat bump** needs you to type the forecast high (no WeatherKit, by design).
- **Active window** isn't derived from your Sleep Focus schedule (not available to third-party apps).
- Not medical advice. The app never suggests more than ~1 L/hour.

**Ideas for later:** WeatherKit behind the toggle (Paid flavor); a watch-side pit-call fallback when the
phone is out of range (needs a dedupe handshake so you never get two buzzes); UI tests for log → undo → edit.

---

## Decisions

Each: what I chose, the alternatives, and why.

### D1. Minimum OS raised to iOS 26 / watchOS 26
- **Alternatives:** iOS 18 / watchOS 11 (brief default); iOS 27 / watchOS 27.
- **Why:** Liquid Glass (`glassEffect`, `GlassEffectContainer`), watchOS `ControlWidgetButton` and Smart Stack
  `RelevanceConfiguration` are all 26+. Going to 26 removes every `if #available` fork and costs nothing in
  hardware: watchOS 26 supports the same watches as watchOS 11 (Series 6+, SE 2, Ultra), and your iPhone 16
  Pro Max runs 26/27. Not 27, because I couldn't confirm 27 keeps the same watch list and nothing needs a 27-only API.

### D2. Storage: one Codable JSON "ledger" file with NSFileCoordinator, not SwiftData
- **Alternatives:** SwiftData in the App Group; GRDB/SQLite; Core Data.
- **Why:** up to four processes write (app, widget extension, notification action, Siri intent) and the watch
  keeps its own copy. The data is tiny (~300 KB/year). SwiftData doesn't see other processes' writes without
  history tracking, and `@Model` classes can't live in a pure package tested on macOS. A value-type `Ledger`
  gives coordinated read-modify-write across processes, a pure testable merge for watch sync, and no migrations.
- **Ceiling:** the whole file is re-encoded on every write. Fine below ~10 MB (decades). Split by month if it matters.

### D3. Domain in a local Swift package (`BoxBoxKit`), tests via `swift test` on macOS
- Pure Foundation, so engine/planner/scoring/merge tests run in about a second with no simulator.
  `Shared/` holds edge code (SwiftUI, App Intents, WatchConnectivity) compiled into several targets as
  source; App Intents metadata extraction is most reliable that way.

### D4. Every drink is a UUID record with a last-writer-wins clock + tombstones
- Edits bump `modified`; deletes set `deleted = true` instead of removing.
- **Why:** merge is "for each id keep the higher `modified`": commutative and idempotent, so the same
  change arriving twice, out of order, or via two channels can never double-count.

### D5. Phone ↔ watch sync: WatchConnectivity, not CloudKit or HealthKit
- `transferUserInfo` queues every change and delivers in order even when the other side is unreachable.
  `applicationContext` also publishes a latest-wins snapshot of the last 3 days, which repairs anything lost.
- **Why not CloudKit:** paid account, iCloud, network, seconds-to-minutes latency. **Why not HealthKit:**
  its watch↔phone sync is opportunistic and can't carry edits/deletes reliably.
- **Trade-off:** WC syncs only when the devices are near each other. The watch keeps logging and catches up.

### D6. Only the iPhone writes water to HealthKit
- Each sample carries the drink UUID as `HKMetadataKeySyncIdentifier` plus a version, so edits replace and
  deletes remove by identifier. **Why phone only:** sync identifiers dedupe per app, so if both wrote,
  Health would double-count. Watch drinks reach Health once synced to the phone.

### D7. Day boundary = 03:00 local wall clock, in the drink's own time zone
- Every drink stores the zone it was logged in, so flying Munich → New York doesn't reshuffle history.
  Rollover uses wall-clock components, so DST days are 23 h / 25 h and still start at 03:00. Tested.

### D8. Each day stores its own plan (target, window, zone)
- Results are recomputed from drinks + that day's plan, so a late watch drink still fixes yesterday's
  result, and changing your weight today doesn't rewrite last month's standings.

### D9. The iPhone is the only notification scheduler
- It plans today + 2 days (≤ 16/day, ≤ 48 pending, under iOS's 64 cap) and replans on every change, so calls
  keep coming even if the app isn't opened. The watch gets them by iOS mirroring; two schedulers would buzz
  twice. Both devices derive a lap's UUID from (notification id, action), so a tap seen by both logs once.

### D10. Widget, Control Center and Siri logs run in the app process (`LiveActivityIntent`)
- So the full pipeline (Health write, watch push, Live Activity) runs immediately. If an OS runs them in the
  extension instead, the file write/replan/reload still happen and Health/watch catch up on next launch.

### D11. Swift 5 language mode for app targets, Swift 6 for the package
- The package is value types only and clean under Swift 6. App targets sit on HealthKit/WC/notification
  delegate callbacks on arbitrary queues, where Swift 6 runtime isolation checks can crash.

### D12. 24-hour clock everywhere
- `HH:mm` regardless of the phone's setting, like a pit-wall timing screen.

### D13. Debug clock (`-clock`) and demo data (`-demo`)
- Screenshots were taken at 05:00, before the race window opens. Both are compiled out of Release.

### D14. Widget/complication screenshots come from an in-app gallery
- `simctl` can't add widgets to a Home Screen or watch face; `-gallery` renders the same widget structs at real sizes.

### D15. Pace curve: linear taper, end rate = 40 % of start rate
- `F(x) = (x − 0.3x²)/0.7`. Sectors carry ≈ 43 / 33 / 24 %, front-loading mornings and keeping the last
  hour before bed light. Closed-form inverse, so "when will the curve reach X" is exact.
- **Alternatives:** flat (doesn't protect sleep); logistic (no closed-form inverse).

### D16. Reminder cadence
- Interval slides from max (on pace) to min (≥ 15 % behind). Silent while ≥ 5 % ahead. First call at window
  start + 30 min, none in the last 20 min.
- **Safety Car** (≥ 25 % behind) calls come at the minimum interval; the copy says sip every 20 min, but
  three buzzes an hour would nag. Catch-up is planned at ≤ 750 ml/h (hard rail 1 L/h); what doesn't fit
  before bed is let go ("projected finish 2.9 L").

### D17. Race result = how closely you tracked the curve
- Tracking error = mean over 10-min samples of deficit/target + ½ × (surplus beyond 15 %)/target. Thresholds
  tuned so the brief's 21:00 chug lands exactly **P8** (tested) and perfect tracking is P1.
- Under 90 % of distance = DNF. Points 25-18-15-12-10-8-6-4-2-1, +1 per purple sector, +2 for a wet race.
- Seasons = calendar months; ghost cars = previous seasons' points by day of month.
- Streak freeze: one per ISO week, auto-applied; it must bridge two flags, so it can't pad a streak's start.
- Pit stops: response time → stop time via a table (≤ ~25 s → sub-2.0 s, 2 min → 2.4 s, 15 min → 6.0 s).
- Unlocks: career-point thresholds, nothing to buy or lose, spread over ~2–3 months.

### D18. Heat bump: manual forecast, not WeatherKit
- WeatherKit needs a paid account, network and location, and the brief asks for no network otherwise. The
  engine supports +250/+500/+750 ml at 25/30/35 °C; you type today's high in Setup.

### D19. Training comes from Health per day, not an onboarding question
- The engine needs each day's actual workouts, which Health provides. Deriving the active window from the
  sleep schedule isn't possible (not exposed to third-party apps), so the window is set in onboarding/Setup.

### D20. Signing flavors: Paid / Free / Minimal
- One build setting picks the entitlement set. Default Free, because this Mac's Xcode only has a Personal
  Team. Minimal requests nothing; the app falls back to private storage and no Health. No flavor crashes.

### D21. The generated `.xcodeproj` isn't committed
- `project.yml` is the source of truth; run `xcodegen` after pulling.

### D22. Watch "box, box" haptic plays on the long-look, not as a notification sound
- watchOS can't play custom sounds or haptics for mirrored iPhone notifications. The iPhone uses a custom
  radio-chirp sound (`radio.caf`).
