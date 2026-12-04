# BOX BOX 🏁

A hydration app for iPhone and Apple Watch, run like a race from the pit wall. Your daily target is
the **race distance**, every drink is a **lap**, drink sizes are **tyre compounds**, and the race engineer
radios you to **box, box** when you fall behind the pace curve. Consistency wins races: chugging 2 L at
21:00 finishes P8, not P1.

Native SwiftUI on iOS 26 / watchOS 26 (built with Xcode 27.2). No accounts, analytics, ads or network
calls. Your data stays on your devices.

| Race | Timing | Telemetry | Garage | Watch |
|---|---|---|---|---|
| ![](screenshots/01-dashboard.png) | ![](screenshots/02-timing.png) | ![](screenshots/03-telemetry.png) | ![](screenshots/04-garage.png) | ![](screenshots/10-watch-race.png) |

---

## Build and run

```bash
brew install xcodegen          # once
cd BoxBox
xcodegen                       # generates BoxBox.xcodeproj from project.yml (not committed)
open BoxBox.xcodeproj
```

Schemes: **BoxBox** (iPhone app, which embeds the widgets, the watch app and the complications) and
**BoxBoxWatch** (watch app on its own).

Unit tests (all pure domain logic) run on the Mac in about a second:

```bash
cd BoxBoxKit && swift test
```

> **Simulator + F-Secure:** on this Mac, F-Secure blocks file writes from freshly built apps anywhere in
> your home folder, and simulator data lives in `~/Library/Developer/CoreSimulator`. The app launches to a blank
> screen because it can't write its data file. Either trust/exclude `~/Library/Developer/CoreSimulator`
> in F-Secure, or use the device set outside `$HOME` that the screenshot scripts use (`tools/.sims`,
> `tools/shoot.sh`). Devices aren't affected. Details in DECISIONS.md › B1.

---

## Install on your iPhone and Apple Watch

1. **Pick your team.** Open `project.yml` and set, at the top:
   - `DEVELOPMENT_TEAM`: your Team ID (Xcode › Settings › Accounts › your team, or developer.apple.com › Membership).
     Your Xcode currently has **James Pan (Personal Team)**, Team ID `3X4Y9XJ746`.
   - `SIGNING_FLAVOR`: `Free` (default) for a Personal Team, `Paid` if you have a paid membership.
   - `BUNDLE_ID_PREFIX`: leave as is unless Xcode says the ID is taken.
2. `xcodegen`, then open the project. Xcode's automatic signing registers the 4 App IDs and the App Group.
3. iPhone: enable **Developer Mode** (Settings › Privacy & Security), plug it in, choose it as the run
   destination, and hit **Run** on the **BoxBox** scheme.
4. Apple Watch: with the watch paired to that iPhone and Developer Mode enabled on the watch too
   (Settings › Privacy & Security on the watch), the watch app installs along with the iPhone app. If it
   doesn't, select the **BoxBoxWatch** scheme with your watch as destination and Run.
5. First launch: go through onboarding and allow **notifications** (the pit calls) and **Apple Health**.
6. Add the widgets: Home Screen (long-press › Edit › Add Widget › Box Box), Lock Screen, Control Center
   (Box, box), the Action button (Settings › Action Button › Controls › Box, box), and a watch face
   complication or the Smart Stack.

**Free Personal Team builds expire after 7 days.** Re-run from Xcode to renew. Your data survives (it's in
the App Group container).

---

## Signing & capabilities

| Capability | What it's for | Paid membership | Free Personal Team | Flavor | Without it |
|---|---|---|---|---|---|
| App Groups | App, widgets, Control Center, intents share one data file | ✅ | Probably ✅ (verify) | Free, Paid | Falls back to app-private storage; widgets/complications show empty data; Settings shows a warning |
| HealthKit | Write water, read workouts/weight/height/energy | ✅ | Probably ✅ (verify) | Free, Paid | No Health export, no wet races; everything else works |
| HealthKit background delivery | Wake the app when a workout finishes → "wet race" pit call | ✅ | ❌ not requested | Paid | Workouts are picked up next time the app opens or a background refresh runs |
| Time Sensitive Notifications | Opt-in: pit calls break through Focus | ✅ | ❌ not requested | Paid | Toggle does nothing; calls respect Focus |
| iCloud / CloudKit | **Not used.** Watch sync is WatchConnectivity (DECISIONS D5) | — | — | — | — |
| Push Notifications | **Not used.** All notifications are local | — | — | — | — |
| WeatherKit | **Not used.** Heat bump takes a manually entered forecast (D18) | — | — | — | — |

"Verify" means I couldn't confirm it overnight: Apple's [Supported capabilities (iOS)](https://developer.apple.com/help/account/reference/supported-capabilities-ios)
table didn't render its checkmarks to my tools. If Xcode refuses a capability for your Personal Team, set
`SIGNING_FLAVOR: Minimal` (no entitlements at all; the app still runs), or delete just that key from
`Config/App-Free.entitlements`.

**Developer portal (paid team):** automatic signing creates everything. To do it by hand, register:
- App IDs: `com.jamespan.boxbox`, `.widgets`, `.watchkitapp`, `.watchkitapp.widgets`
- App Group `group.com.jamespan.boxbox`, enabled on all four App IDs
- On `com.jamespan.boxbox`: HealthKit (with Background Delivery) and Time Sensitive Notifications

Free provisioning also caps how many App IDs you can register per week. Box Box uses four, so avoid churning
`BUNDLE_ID_PREFIX`.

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

All the "why X over Y" lives in **DECISIONS.md**.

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

`tools/screenshots.sh` rebuilds every screenshot in `screenshots/` from a clean install.

---

## Known limitations

- **Watch pit calls are mirrored from the iPhone.** Away from your phone (e.g. at the pool) the watch
  logs fine but won't buzz. The custom "box, box" haptic plays on the long-look / in-app; the first wrist
  tap is the system's (watchOS doesn't allow custom haptics for mirrored notifications).
- **WatchConnectivity only syncs when the devices are near each other.** Offline watch laps queue and arrive later.
- **HealthKit background delivery** for workouts is best-effort on iOS and needs the Paid flavor. A swim
  recorded on the watch reaches the phone when Health syncs, so the wet-race call can lag the workout.
- **Live Activity** updates whenever the app process runs (every log goes through it). There's no push
  server, so between logs only the countdown ticks.
- **Heat bump** needs you to type the forecast high (no WeatherKit, by design).
- **Active window** isn't derived from your Sleep Focus schedule (not available to third-party apps).
- Not medical advice. The app never suggests more than ~1 L/hour.
