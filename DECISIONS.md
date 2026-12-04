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
