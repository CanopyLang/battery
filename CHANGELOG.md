# Changelog

## 1.2.0 (unreleased)

- `changes : (Status -> msg) -> Sub msg`: follow the battery live. Fires with the current
  `Status` when the subscription starts, then whenever charging starts or stops or the level
  moves by a whole percent (smaller changes and the host's voltage/temperature updates are not
  delivered). For reacting to being docked or plugged in without polling. `Battery` is now an
  `effect module` (subscription only, like canopy/navigation's `Lifecycle`): one host stream
  runs while a `changes` subscription exists and stops with the last one. `status` and its wire
  contract are unchanged.
- Android `BatteryModule.java`: a `changes` stream (native.json `"streaming": ["changes"]`) over
  `ACTION_BATTERY_CHANGED`, `ACTION_POWER_CONNECTED` and `ACTION_POWER_DISCONNECTED` on the
  application context, primed with the current reading on every subscribe and filtered to whole
  percent / charging changes.
- iOS `CanopyBatteryModule.mm` is now a `CanopyStreamingModuleBase` with the same `changes`
  channel over `UIDeviceBatteryStateDidChangeNotification` and
  `UIDeviceBatteryLevelDidChangeNotification` ([MAC-VALIDATE]: not compiled on a Mac yet).
- The decoder and the change rule live in `Battery.Change` (not exposed); `tests/Test/Battery.can`
  tests them.
- `examples/batterytest` (status, the `changes` lines, unsubscribe/subscribe) and
  `examples/batterytest/check-on-emulator.sh`, which drives it on a headless emulator through
  `dumpsys battery` (plug, unplug, level, a temperature-only update that is not delivered).

## 1.1.0 (unreleased)

- **The Canopy API now lives in this package** (CONSOLIDATION W2-4, rules R1 and R2). The module
  is `Battery` (was `Native.Battery` in canopy/native 0.1.0, which no longer exposes it as of 0.2.0).
  Same functions, types and wire contract.
- `BatteryModule.java` completes every call through the host runtime's `com.canopyhost.ModuleReply`
  (CONSOLIDATION W2-3); its private resolve/reject copies are gone. No wire change.
- Added `tests/Test/Battery.can` (device-free contract tests on `Native.Testing.Host`) and the
  `canopy/test` test dependency. Depends on canopy/native 0.2.0 or later.
- Migration: depend on `canopy/battery` and replace `import Native.Battery` with `import Battery`
  (`Native.Battery.status` becomes `Battery.status`).
