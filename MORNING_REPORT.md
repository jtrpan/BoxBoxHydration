# Morning report: BOX BOX 🏁

Good morning. Every milestone is built, stretch goals included: both schemes compile, all 73 unit tests
pass, and the app, widgets and watch run in the simulator. One thing on your Mac needs your attention:
**F-Secure** (see "Blocked").

![Contact sheet](screenshots/contact-sheet.png)

## TL;DR: install it today

1. `cd BoxBox && xcodegen && open BoxBox.xcodeproj`
2. In `project.yml`, set `DEVELOPMENT_TEAM: "3X4Y9XJ746"` (your Personal Team). Leave `SIGNING_FLAVOR: Free`.
   Re-run `xcodegen`.
3. iPhone with Developer Mode on → scheme **BoxBox** → Run. The watch app comes along (Developer Mode
   on the watch too).
4. If Xcode rejects a capability for the Personal Team, set `SIGNING_FLAVOR: Minimal` and run again.
   Everything works except shared widget data and Health. Full table in README › Signing.
5. Onboard, allow notifications + Health, add the widgets and the Control Center control.

Free builds expire after 7 days. Re-run to renew; data is kept.

## What got built

| Milestone | Status | Notes |
|---|---|---|
| M1 Scaffold + engine | ✅ | XcodeGen, 4 targets, `BoxBoxKit` package, target engine + pace curve + tests |
| M2 iPhone core | ✅ | Dashboard (telemetry ring, sectors, ghost pace marker, delta, tyres), undo, timing sheet with edit/delete, setup, onboarding (lights-out), HealthKit water write/edit/delete |
| M3 Reminder engine | ✅ | Adaptive 3-day plan (≤ 48 pending), actionable +soft/+medium/snooze, replan on every log from any surface, radio-chirp sound, opt-in Time Sensitive |
| M4 iPhone widgets | ✅ | Home small/medium/large with one-tap buttons, Lock circular/rectangular/inline, StandBy, Control Center/Action button, App Shortcuts + custom-amount intent |
| M5 Watch | ✅ | Glanceable race page, Double Tap logs default tyre, tyre buttons, Digital Crown dial (50 ml detents + haptics), 4 complication families, Smart Stack relevance, WatchConnectivity sync, "box, box" haptic |
| M6 Gamification | ✅ | Race results by pace-tracking (chug at 21:00 → P8, tested), points, monthly seasons + ghost cars, streaks with weekly freeze, pit-stop timer, 14 trophies, garage (4 liveries, 4 helmets, 4 voice packs, 4 app icons) |
| M7 Wet races | ✅ | Workouts from Health (observer + background delivery), +~500 ml/h by intensity (swims never discounted), post-workout pit call |
| M8 Polish | ✅ | Spring/numeric-text animations, haptics, chequered-flag celebration, Reduce Motion, VoiceOver labels on every gauge, contrast check for all liveries, empty/error states |
| M9 Stretch | ✅ / ⚠️ | Live Activity + Dynamic Island stint countdown ✅, CSV export ✅, heat bump ✅ **with manual forecast entry, not WeatherKit** (D18) |

About 6,300 lines of Swift plus 760 lines of tests, with one commit per milestone (`git log`).

## What's tested

`cd BoxBoxKit && swift test` runs 73 tests in 12 suites, all green, in about 0.1 s on the Mac:

- **DayClockTests:** 02:59 vs 03:00 rollover, month/year edges, Berlin spring-forward (23 h) and fall-back (25 h) days, wall-clock windows on DST days, windows across midnight, **travel** (a drink keeps its Munich day after you fly to New York), ISO weeks.
- **TargetEngineTests:** 84 kg × 33 → 2.8 L; 2 km swim → 450 ml (400–500 ✔), hard swim with energy → 500, swims never discounted; explanation string; override; heat; caps.
- **PaceCurveTests:** endpoints, monotonic, front-loaded sector shares, exact inverse.
- **ReminderPlannerTests:** lights-out call, denser when ignored, min interval when far behind, quiet when ahead, logging pushes the next call out, window end, snooze, ≤ 48 pending across 3 days, fired-call bookkeeping.
- **RaceTests:** flags, Safety Car catch-up never over 1 L/h and accepts a shortfall, live sectors, wet-race replanning.
- **ScoringTests / PitStopTests / StreakTests / SeasonAndTrophyTests:** P1 for consistency, **P8 for the 21:00 chug**, DNF under 90 %, bonuses, pit-stop mapping and first-response rule, streak freeze rules, seasons, all 14 trophies, garage unlocks.
- **MergeTests / StoreTests:** idempotent, commutative, tombstone wins, deterministic notification IDs land once, LWW settings, JSON round trip, tolerant decoding of old files, **unreadable files are kept, not overwritten**, 40 concurrent writers lose nothing, CSV.

**Runtime self-test in the simulator** (`-selftest`, report written to the App Group):

```
authorized: true (provisional)       categories: PIT_CALL [+250 ml, +500 ml, Snooze 20 min]
lapsAdded: 2   ← one direct log + the same "+250" action delivered twice (phone + watch) → landed once
pending: 36    ← today's remaining calls + 2 days ahead, under the 64 limit, with radio copy + sound
snoozeUntil: 14:40 (20 min)          inAppGroup: true          health: available
```

Also verified by running: phone → watch sync between the paired simulators (the watch picked up the phone's laps and pit-call plan).

## Screenshots (`screenshots/`)

| File | What |
|---|---|
| 01-dashboard, 09-dashboard-neon, 01b-dashboard-glacier | Race dashboard in three liveries (the yellow "pit wall offline" panel is because the simulator has no notification permission) |
| 02-timing | Timing tower with lap gaps and pit-stop times |
| 03-telemetry | Intake vs target, sector heatmap, streak, championship |
| 04-garage | Career points, next unlock, trophy cabinet |
| 05/06-widget-gallery | Every iPhone widget family, the Live Activity and StandBy, rendered from the real widget views |
| 07-setup, 08-onboarding | Setup and the lights-out onboarding |
| 10–13-watch-* | Watch race page, tyres, crown dial, complications |
| icon-verde.png | App icon (generated, original art) |

Screenshots use demo data and a debug clock set to 14:20 (it was 05:00 when I took them). Re-shoot
everything with `tools/screenshots.sh`.

## Blocked / needs you

1. **F-Secure blocks freshly built simulator apps from writing inside your home folder.** Every
   rename/unlink stalls ~20 s, then fails with EPERM. I reproduced it with a 10-line host binary, so it
   isn't the app. Simulator data lives in `~/Library/Developer/CoreSimulator`, so in Xcode's normal
   simulators Box Box shows a blank screen. I didn't touch your AV settings: I ran my simulators from
   a device set in `/private/tmp` instead. **Fix:** trust/exclude `~/Library/Developer/CoreSimulator` (or
   Xcode-built apps) in F-Secure. Physical devices aren't affected.
2. **Free-team capabilities aren't verified.** I couldn't read Apple's capability table, so the Free flavor
   requests App Groups + HealthKit on a best guess. Fallback: `SIGNING_FLAVOR: Minimal`.
3. **Needs real hardware to confirm:** pit calls mirrored to the watch with action buttons, Double Tap,
   crown haptics, Health background delivery after an actual swim, Live Activity on the Lock Screen.

## Decisions worth a look (DECISIONS.md)

- **D1** iOS/watchOS 26 minimum (Liquid Glass, watch Controls/relevance APIs, and no hardware cost vs 18/11).
- **D2/D4/D5** JSON ledger + NSFileCoordinator instead of SwiftData. UUID last-writer-wins merge, sync over WatchConnectivity (not CloudKit).
- **D6** Only the iPhone writes Health (sync identifiers dedupe per app, not across phone/watch).
- **D9** Only the iPhone schedules pit calls; the watch gets them mirrored.
- **D16/D17** Reminder cadence and scoring rules, with the numbers.
- **D18** Manual heat input instead of WeatherKit.

## If I had another night

- WeatherKit behind the toggle (Paid flavor) and a "suggest window from sleep data" button.
- A watch-side pit-call fallback when the phone is out of range (needs a dedupe handshake so you never get two buzzes).
- UI tests driving the log → undo → edit flow once the simulator works without the AV workaround.
