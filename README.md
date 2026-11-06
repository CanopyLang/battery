# canopy/battery

Read the battery level (0.0..1.0), whether it is charging and whether it is plugged in, once
(`Battery.status`) or live
(`Battery.changes`). No permission is needed.

Under CONSOLIDATION rule R1 (`canopy/native/plans/CONSOLIDATION.md`) the package owns every part
of the capability:

| Part | File |
|---|---|
| Canopy API | `src/Battery.can` (effect module `Battery`), `src/Battery/Change.can` (decoder + change rule, not exposed) |
| Android impl | `native/android/BatteryModule.java` |
| iOS impl | `native/ios/CanopyBatteryModule.mm` ([MAC-VALIDATE]: not compiled on a Mac yet) |
| Autolink manifest | `native.json` (module `Battery`, kind `jni`, streaming channel `changes`) |

## Usage

Add `canopy/battery` to the app's dependencies and import the module:

```elm
import Battery
import Task

Task.attempt GotBattery Battery.status

subscriptions model =
    Battery.changes BatteryChanged   -- now, then on a plug / charging flip or a whole-percent change
```

`canopy-native` finds the package in the dependency graph, adds its `native/android` and
`native/ios` sources to the app build and generates the `registerModule("Battery")` call. No edits to
`canopy/native` or the host shell are needed. Without the native module linked (a web build) the
call fails with `Native.Module.ModuleNotFound "Battery"`.

## Wire contract

| Method | Args | Reply |
|---|---|---|
| `status` | `{}` | `{"level": Float, "charging": Bool, "plugged": Bool}` (level 0.0..1.0; charging: charging or full; plugged: on external power, also while a docked device holds its charge and reports not charging) |
| `changes` (stream) | `{}` | the same object per event: the current reading on subscribe, then one per whole-percent level change, charging flip or plugged flip |

Errors use the shared `{"code", "message"}` shape (`com.canopyhost.ModuleReply`), which
`Native.Module` reports as `Rejected "code:message"`.

## Tests

```sh
canopy test tests/
```

`Native.Testing.Host` (canopy/native) stands in for the host dispatcher: the tests check the
module and method names, the args JSON, the reply decoding, a rejection and the
`ModuleNotFound` failure, plus the `changes` event decoder and change rule (`Battery.Change`).

`examples/batterytest` is a small app that shows `status` and every `changes` reading.
`examples/batterytest/check-on-emulator.sh` builds nothing itself: after
`canopy-native apk examples/batterytest --local` it boots a headless emulator, plugs, unplugs
and sets the level with `dumpsys battery`, and prints what the app received. Run both on the
build box (`canopy-remote run`), not on a laptop.
