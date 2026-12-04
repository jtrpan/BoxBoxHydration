# BOX BOX — Milestone plan

**Status (2026-12-04, 06:00): all milestones done, including the stretch goals; heat bump uses manual input
instead of WeatherKit. See MORNING_REPORT.md.**

Toolchain found (2026-12-04): Xcode 27.2 (27B52), Swift 6.4.2, iOS 27.2 + watchOS 27.2 SDKs,
iOS 27.2 simulator runtime, watchOS 27.2 simulator runtime (downloaded at start), XcodeGen 2.49.
Minimums: **iOS 26 / watchOS 26** (raised from 18/11; see DECISIONS.md D1).

Every milestone ends with: `swift test` (BoxBoxKit) green, `xcodebuild` for the iOS scheme
(which also builds the embedded watch app + both widget extensions) and the watch scheme green,
then a git commit.

## Layout

```
BoxBox/
  project.yml            XcodeGen spec. Team + bundle prefix + App Group: top of file, one spot.
  BoxBoxKit/             Swift package, pure domain + persistence. All unit tests live here.
  Shared/                Edge code compiled into several targets: Core (pipeline, notifications), UI (theme,
                         gauges), Model, Sync (WatchConnectivity), Phone (intents, widget + Live Activity
                         views), Wrist (complication views)
  Config/                Entitlements per signing flavor (Paid / Free / Minimal)
  App/                   iPhone app
  Widgets/               iPhone widget extension (Home, Lock, StandBy, Control, Live Activity)
  Watch/                 watchOS app (single-target, standalone-capable)
  WatchWidgets/          watchOS widget extension (complications + Smart Stack)
  tools/                 icon + radio-sound generators, screenshot script
  screenshots/
```

## Milestones

1. **Scaffold + engine.** Package with models, DayClock (rollover/DST/travel), TargetEngine,
   PaceCurve, LedgerStore (file-coordinated JSON in App Group) + merge. Tests. project.yml with
   4 targets, placeholder UI. Both schemes compile.
2. **iPhone core.** RaceModel, dashboard (telemetry gauge, delta, sectors, tyre buttons), undo
   snackbar, timing sheet with edit/delete, settings basics, onboarding, HealthKit water write +
   reconcile, liveries/theme.
3. **Reminder engine.** Pure ReminderPlanner + RaceEngineer voice lines (tests), notification
   scheduling (≤ 48 pending, 3 days), actionable category (+soft/+medium/snooze), replan on every
   log from any surface, custom radio sound.
4. **iPhone widgets + controls + Shortcuts.** Home small/medium/large with interactive buttons,
   Lock circular/rectangular/inline, StandBy rendering, Control Center control, App Shortcuts +
   custom-amount intent. Timeline reload after every log.
5. **Watch.** Watch app (gauge, tyre buttons, crown dial, double tap), WatchConnectivity sync with
   UUID/LWW merge, complications (circular/corner/rectangular/inline), Smart Stack relevance,
   notification handling + "box box" haptic.
6. **Gamification.** Race results (pace-tracking score), points, seasons + ghost cars, streaks with
   weekly freeze, pit-stop timer, achievements, garage unlocks (liveries, helmets, voice packs,
   alternate icons). Tests.
7. **Wet races.** HealthKit workout read + background delivery observer, training add-on,
   post-workout reminder, onboarding prefill from Health.
8. **Polish.** Animations, chequered flag, haptics, alternate icons, accessibility (VoiceOver,
   Dynamic Type, Reduce Motion, contrast), empty/error states. Screenshots + review.
9. **Stretch.** Live Activity stint countdown, CSV export, WeatherKit heat bump (behind toggle).

Then: README.md, MORNING_REPORT.md.
