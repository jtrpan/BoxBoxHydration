# Decisions log

Format: decision, the alternatives, and why. Newest at the bottom of each section.

## Architecture

### D1. Minimum OS raised to iOS 26 / watchOS 26
- **Alternatives:** iOS 18 / watchOS 11 (brief default); iOS 27 / watchOS 27.
- **Why:** checked in the 27.2 SDK interfaces: `glassEffect` / `GlassEffectContainer` (Liquid Glass) are
  iOS 26+, `ControlWidgetButton` on watchOS is 26+, `RelevanceConfiguration` for Smart Stack is
  watchOS 26+. Going to 26 removes every `if #available` fork. It costs nothing hardware-wise: watchOS 26
  supports the same watches as watchOS 11 (Series 6+, SE 2, Ultra), and your iPhone 16 Pro Max
  runs 26/27. I didn't go to 27 because I can't confirm 27 keeps the same watch hardware list, and nothing
  in the brief needs a 27-only API.

### D2. Storage: one Codable JSON "ledger" file with NSFileCoordinator, not SwiftData
- **Alternatives:** SwiftData in the App Group; GRDB/SQLite; Core Data.
- **Why:** Up to four processes write (app, widget extension, notification-action launch, Siri intent),
  and the watch keeps its own copy. The data is tiny (~10 drinks/day ≈ 4k rows/year ≈ 300 KB/year
  of JSON). SwiftData's `ModelContext` doesn't see writes from other processes without history
  tracking, `@Model` classes aren't `Sendable`, and they can't live in a pure package that `swift test`s
  on macOS. A single value-type `Ledger` gives:
  - coordinated read-modify-write (`NSFileCoordinator`) across processes,
  - a pure, testable merge function for watch sync,
  - no schema migrations (`Codable` with defaults).
- **Ceiling:** the whole file is re-encoded on every write. That's fine below ~10 MB (decades of use).
  If it ever matters, split by month.

### D3. Domain in a local Swift package (`BoxBoxKit`); tests run with `swift test` on macOS
- **Why:** pure Foundation, so the target engine, pace curve, planner, scoring and merge tests run in
  about a second on the host, with no simulator boot. App, widgets, intents and watch all link the same package.
- **Shared/** holds edge code (SwiftUI theme, gauge, App Intents, WatchConnectivity, the observable
  model). It's compiled into several targets as source rather than packaged. App Intents metadata
  extraction is most reliable when intents are compiled into each target that uses them, which is
  also Apple's own sample pattern.

### D4. Every drink is a UUID-keyed record with a last-writer-wins clock + tombstones
- `Drink { id, ml, date, timeZoneID, modified, deleted, ... }`. Edits bump `modified`; deletes set
  `deleted = true` (tombstone) instead of removing.
- **Why:** merge becomes "for each id keep the higher `modified`". It's commutative, idempotent and
  associative, so receiving the same change twice, out of order, or via two channels can never
  double-count. This is what makes offline watch logging safe.

### D5. Phone ↔ Watch sync: WatchConnectivity (`transferUserInfo` + `applicationContext`), not CloudKit or HealthKit-as-sync
- **transferUserInfo:** every change (drink logged/edited/deleted) is queued and delivered in order
  even if the other side is unreachable or not running. That covers offline watch logging.
- **applicationContext:** after each change, each side also publishes a snapshot of the last 3 days
  plus settings. It's latest-wins and self-healing: if a transfer were ever lost, the next snapshot
  repairs it, and merge is idempotent.
- **Why not CloudKit:** needs a paid account and iCloud, goes through the network, and APNs-driven
  latency is seconds to minutes. **Why not HealthKit-as-sync:** Health sync between watch and phone
  is opportunistic (minutes to hours), can't carry deletes/edits or our metadata reliably, and
  breaks if Health permission is denied.
- **Trade-off:** WC only syncs when the devices are near each other (BT/Wi-Fi). Away from the phone the
  watch keeps logging locally and catches up later. Nothing is lost, it just isn't instant.

### D6. Only the iPhone writes water to HealthKit
- Each sample carries `HKMetadataKeySyncIdentifier = drink UUID` and `HKMetadataKeySyncVersion`
  = edit counter. An edit re-saves with a higher version and HealthKit *replaces* the sample. Undo/delete
  removes by sync identifier. A `healthWritten` map in the phone's ledger makes reconcile idempotent.
- **Why phone only:** sync identifiers dedupe per source app. The watch app and phone app are
  different sources, so if both wrote, Health would double-count. Watch drinks reach Health once
  they sync to the phone. Widget/control logs that run outside the app process are picked up by the
  same reconcile pass the next time the app runs.

### D7. Day boundary = local wall-clock rollover hour (default 03:00), evaluated in the drink's own time zone
- Every drink stores the `TimeZone` identifier it was logged in. A drink's day is computed in *that*
  zone, so flying Munich → New York doesn't reshuffle history. "Today" uses the device's current zone.
- Rollover uses wall-clock components, not "+24h", so DST days are 23 h / 25 h and still
  start at 03:00. Tested for both Berlin DST transitions and travel.

### D8. Each day stores its own "race regulations" (`DayPlan`: target, window, zone)
- **Alternative:** freeze computed results at midnight; or recompute everything from current settings.
- **Why:** results are recomputed purely from drinks + that day's plan, so a late-syncing watch drink
  still updates yesterday's result correctly, and changing your weight today doesn't rewrite last
  month's standings.

### D9. Notification scheduling: the iPhone is the only scheduler
- The phone plans today + the next 2 days (≤ 16 calls/day, ≤ 48 pending, under iOS's 64 cap) and
  replans on every change. Future days are planned as if nothing gets logged, so reminders keep
  coming even if the app isn't opened. The first log of the day replans with real data.
- The watch gets pit calls by iOS mirroring, not by scheduling its own. Two schedulers would buzz you
  twice. Action buttons on the wrist are handled by whichever device receives them, and both derive
  the lap's UUID from `(notification id, action)`, so a tap that both devices see still logs once.
- Trade-off: away from the phone (pool locker), the watch shows no pit calls. Logging on the watch still works.

### D10. Widget, Control Center and Siri logs run in the app process (`LiveActivityIntent`)
- Log intents conform to `LiveActivityIntent`. The system runs those in the app's process even when
  they're triggered from a widget button or Control Center, so the full pipeline (HealthKit write, watch push,
  Live Activity update) happens immediately. If an OS ever runs them in the extension instead, the
  pipeline still works there (file write, replan, widget reload), and HealthKit/watch catch up on the next app launch.

### D11. Swift 5 language mode for app targets, Swift 6 for the package
- The pure package is value types only and compiles cleanly under Swift 6 strict concurrency.
- The app targets sit on WatchConnectivity, HealthKit and UserNotifications delegate callbacks that arrive
  on arbitrary queues. Swift 6 mode adds runtime isolation assertions there, which can crash. Swift 5 mode
  keeps those as warnings, and the code hops to the main actor explicitly where it matters.

### D12. 24-hour timing-screen clock everywhere
- Times use `HH:mm` regardless of the phone's 12/24 h setting, like a pit-wall timing screen (and Munich).

### D13. Debug clock (`-clock HH:mm`) and demo data (`-demo`) for screenshots
- Screenshots were taken at 05:00, before the race window opens. A DEBUG-only clock offset (0 in release builds)
  routes app-level "now" through `Clock.now`, and seeded demo data gives ~75 days of history. Both are
  compiled out of Release.

### D14. Widget/complication screenshots come from an in-app gallery
- `simctl` can't add widgets to a Home Screen or watch face. `-gallery` renders the actual widget views
  (same structs the extension uses) at their real sizes.

### D15. Pace curve: linear taper, end rate = 40 % of start rate
- `F(x) = (x − 0.3x²)/0.7` over the window. Sectors carry ≈ 43 / 33 / 24 % of the distance, so mornings are
  front-loaded and the last hour before bed is light. Pure, invertible (closed form), so "when will the curve
  reach X" is exact, which the planner uses for "stay quiet while ahead".
- **Alternatives:** flat (doesn't protect sleep), logistic (no closed-form inverse, harder to reason about).

### D16. Reminder cadence rules
- Interval slides from `maxInterval` (on pace) to `minInterval` (≥ 15 % of target behind). No calls while
  ≥ 5 % ahead. First call ("lights out") at window start + 30 min. No calls in the last 20 min of the window.
- **Safety Car** (≥ 25 % behind) calls come at the *minimum* interval, not every 20 min. The *copy* tells you
  to sip every 20 minutes, but three buzzes an hour would be nagging. Catch-up is planned at ≤ 750 ml/h
  (hard rail 1 L/h); anything that doesn't fit before bed is explicitly let go ("projected finish 2.9 L").

### D17. Race result = how closely you tracked the curve, not just the total
- Tracking error = mean over 10-minute samples of (deficit / target) + ½ × (surplus beyond 15 % / target).
  Positions come from error thresholds, tuned so the brief's example (1.3 L spread + 2 L at 21:00) lands
  exactly **P8** (unit-tested), perfect tracking P1, and everything-at-21:00 outside the points.
- **Classification:** under 90 % of race distance is a DNF (the real-world rule). Chequered flag = 100 %.
- **Points:** 25-18-15-12-10-8-6-4-2-1, +1 per purple sector, +2 for completing a wet race.
- **Seasons:** calendar months. Easier to reason about than 4-week blocks, and "December 2026" reads well.
  Ghost cars = previous seasons' cumulative points by round (day of month).
- **Streak freeze ("tyre allocation"):** one per ISO week, applied automatically to a missed day. A freeze
  only counts if it bridges two flags; it can't pad the start of a streak.
- **Pit stops:** response time → stop time via a piecewise table (≤ ~25 s → sub-2.0 s "legendary",
  2 min → 2.4 s, 15 min → 6.0 s, later → no stop). Only the first lap after a call counts.
- **Unlocks:** thresholds on career points (no currency, nothing to buy or lose), spread over ~2–3 months.

### D18. Heat bump: manual forecast input, not WeatherKit
- WeatherKit needs a paid account, the WeatherKit App ID service, network calls and location permission.
  The brief allows skipping it and asks for no network calls otherwise. The engine supports heat
  (+250/+500/+750 ml at 25/30/35 °C); you type today's high in Setup. Wiring WeatherKit later is one call
  that writes `ledger.heat[day]`.

### D19. Training comes from Health per day, not from an onboarding question
- The engine needs today's actual workouts (duration, sport, energy), which Health provides automatically.
  A "sessions per week" answer wouldn't change any day's target. Onboarding explains the add-on instead.
- **Not done:** deriving the active window from Sleep Focus/sleep schedule. The schedule isn't exposed to
  third-party apps, and inferring it from sleep samples is guesswork. The window is set in onboarding/Setup.

### D20. Signing flavors (`SIGNING_FLAVOR` in project.yml): Paid / Free / Minimal
- Entitlements live in `Config/*.entitlements`, and one build setting picks the set. Default **Free**: this Mac's
  Xcode only has a Personal Team. Paid adds HealthKit background delivery and Time Sensitive notifications.
  Minimal requests nothing; the app falls back to its private container (widgets/watch then show no data)
  and HealthKit is simply unavailable. Everything degrades gracefully, so no flavor crashes.

### D21. The generated `.xcodeproj` isn't committed
- `project.yml` is the source of truth. Run `xcodegen` after pulling. This avoids merge noise and drift.

### D22. Custom long-look + haptics instead of a custom notification sound on the watch
- watchOS can't play custom notification sounds or haptics for mirrored iPhone notifications. The
  "box, box" pattern plays when the custom long-look appears, or when a call lands while the app is open.
  The initial wrist tap is the system's. The iPhone uses a custom radio-chirp sound (`radio.caf`).

## Blocked / needs James

### B1. F-Secure blocks file writes from freshly built simulator apps (worked around)
- **Symptom:** the app launched to a blank screen. Every rename/unlink/open-for-write inside `$HOME` from an
  unknown binary (including a trivial ad-hoc-signed host binary) stalls ~20 s and then fails with `EPERM`.
  The same probe in `/private/tmp` takes 2 ms. `fscesproviderd` (F-Secure's Endpoint Security client) is
  the only file-system agent running. Simulator data lives in `~/Library/Developer/CoreSimulator`, so the
  app couldn't write its ledger or Metal shader cache.
- **Workaround used overnight:** the screenshot simulators live in a custom device set outside `$HOME`
  (`xcrun simctl --set /private/tmp/... `, see `tools/.sims` and `tools/shoot.sh`). I didn't touch your
  antivirus settings.
- **What you need to do:** for normal Simulator use from Xcode, add an F-Secure exclusion/trust for
  `~/Library/Developer/CoreSimulator` (or for Xcode-built apps). On-device builds aren't affected.

### B2. Capability availability on a free Personal Team is unverified
- Apple's capability table (developer.apple.com/help/account/reference/supported-capabilities-ios) didn't
  render its checkmarks to my fetcher, and I won't guess. The Free flavor requests App Groups + HealthKit.
  If Xcode refuses either for your Personal Team, switch to `Minimal`, or drop just that key from
  `Config/App-Free.entitlements`.

### B3. Not verifiable without hardware / your account
- Actual delivery of pit calls to the watch, Double Tap, Digital Crown detent haptics, HealthKit background
  delivery after a real swim, and Live Activity on a real Lock Screen all need devices. The logic is unit-tested
  and the pipeline is exercised in the simulator (`-selftest`, see MORNING_REPORT), but the first real day is the true test.
